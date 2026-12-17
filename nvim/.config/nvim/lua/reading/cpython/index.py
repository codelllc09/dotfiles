"""Index an exact CPython release without executing any downloaded code."""

import argparse
import base64
import bisect
import hashlib
import json
import re
import subprocess
import tarfile
import tempfile
from collections import defaultdict
from pathlib import Path

# CPython places the function name at column zero or on the return type line.
# Accept a body, never a prototype, and preserve exact row and column for jumps.
FUNCTION = re.compile(
    r"^(?:(?:\w+\**[ \t]+)+\**)?(?P<name>\w+)[ \t]*\((?:[^();{}#]|\([^();{}#]*\))*\)\s*"
    r"(?:/\*\[clinic end generated code:[^\n]+\*/\s*)?\{", re.M
)
CLINIC = re.compile(r"/\*\[clinic input\](.*?)\[clinic start generated code\]\*/", re.S)
TABLE = re.compile(r"\b(PyMethodDef|PyTypeObject|PyModuleDef)\s+\w+\s*(?:\[\])?\s*=\s*\{(.*?)^\};", re.M | re.S)
MACRO = re.compile(r"^#define[ \t]+(\w+)\((\w+),.*?(?<!\\)$", re.M | re.S)


class Index:
    def __init__(self):
        self.exports = defaultdict(set)
        self.symbols = defaultdict(set)
        self.wrappers = {}

    def add(self, path, text):
        builtin = path.startswith("Objects/") or path == "Python/bltinmodule.c"
        lines = [0] + [m.end() for m in re.finditer("\n", text)]
        ends = [m.start() for m in re.finditer(r"^}", text, re.M)]
        functions = {}
        for match in FUNCTION.finditer(text):
            name = match["name"]
            start = match.start("name")
            row = bisect.bisect(lines, start)
            end = bisect.bisect_left(ends, match.end())
            if end == len(ends):
                continue
            private = path.endswith(".c") and bool(re.search(r"\bstatic\b", text[lines[max(0, row - 2)]:start]))
            location = (path, row, start - lines[row - 1], bisect.bisect(lines, ends[end]), private)
            self.symbols[name].add(location)
            if "/*[clinic end generated code:" in match[0]:
                functions[match.start()] = (name, location)

        # Clinic binds the Python-qualified name directly to the following C body.
        # The name after 'as' need not resemble the Python name or end in _impl.
        for block in CLINIC.finditer(text):
            spec = re.search(r"^(\w[\w.]*)(?: as \w+)?(?: = [\w.]+| -> .+)?[ \t]*$", block[1], re.M)
            if not spec:
                continue
            start = block.end()
            while start < len(text) and text[start].isspace():
                start += 1
            sig = text.find("\n", start)
            function = functions.get(start) or functions.get(sig + 1)
            if not function:
                continue
            public = spec[1]
            if builtin:
                public = "builtins." + public
            self.exports[public].add(function)

        # Some wrappers are defined via token pasting: PREFIX_##argument(...).
        # Keep the macro body and invocation separate, never synthesize source.
        templates = {}
        for macro in MACRO.finditer(text):
            signature = re.search(r"(\w+)##" + macro[2] + r"\s*\(", macro[0])
            if signature:
                templates[macro[1]] = (signature[1], bisect.bisect(lines, macro.start()),
                                       bisect.bisect(lines, macro.end()))
        if templates:
            for call in re.finditer(r"^(\w+)\((\w+),", text, re.M):
                if call[1] in templates:
                    prefix, first, last = templates[call[1]]
                    impl = prefix + call[2]
                    row = bisect.bisect(lines, call.start())
                    end = text.find("\n", call.start())
                    while 0 < end < call.start() + 4096 and text[end - 1] != ")":
                        end = text.find("\n", end + 1)
                    if not 0 < end < call.start() + 4096:
                        continue
                    loc = (path, row, call.start(2) - call.start(), bisect.bisect(lines, end), True)
                    self.symbols[impl].add(loc)
                    self.wrappers[loc] = dict(first=first, last=last, argument=call[2])

        # Non-Clinic registrations use tp_methods/m_methods. Join within a single
        # translation unit so identical table names in other files never collide.
        owners = defaultdict(set)
        methods = {}
        method_macros = dict(re.findall(r"^#define[ \t]+(\w+_METHODDEF)\s+\\\n([^\n]+)", text, re.M))
        for block in TABLE.finditer(text):
            body = block[2]
            table = re.search(r"(\w+)\s*(?:\[\])?\s*=", block[0])[1]
            if block[1] == "PyMethodDef":
                body = re.sub(r"\b\w+_METHODDEF\b", lambda m: method_macros.get(m[0], m[0]), body)
                methods[table] = re.findall(
                    r'\{\s*"(\w+)"\s*,\s*(?:\([\w *]+\)\s*(?:\(void\s*\(\*\)\s*\(void\)\)\s*)?'
                    r'|_?PyCFunction_CAST\()?\s*(\w+)\)?\s*,', body
                )
            elif block[1] == "PyTypeObject":
                owner = re.search(r'(?:PyVarObject_HEAD_INIT\([^)]*\)|\.tp_name\s*=)\s*"([\w.]+)"', body)
                if not owner:
                    continue
                name = owner[1]
                if "." not in name and builtin:
                    name = "builtins." + name
                slots = dict((slot, impl) for impl, slot in re.findall(
                    r"\b([a-zA-Z_]\w*)\s*,\s*/\*\s*tp_(methods|init|new)\b", body))
                slots.update(re.findall(r"\.tp_(methods|init|new)\s*=\s*(?:\([\w *]+\)\s*)?(\w+)", body))
                if "methods" in slots:
                    owners[slots["methods"]].add(name)
                for slot, dunder in (("new", "__new__"), ("init", "__init__")):
                    if slot in slots:
                        self.register(name + "." + dunder, slots[slot], path)
            else:
                module = re.search(r'PyModuleDef_HEAD_INIT,\s*(?:\.m_name\s*=\s*)?"([\w.]+)"', body)
                if module:
                    for candidate in re.findall(r"\b(\w+)\s*,", body):
                        owners[candidate].add(module[1])
        for table, entries in methods.items():
            for owner in owners[table]:
                for name, impl in entries:
                    self.register(owner + "." + name, impl, path)

    def register(self, public, impl, path):
        for loc in self.symbols.get(impl, ()):
            if loc[0] == path:
                self.exports[public].add((impl, loc))

    def write(self, root):
        exports = {}
        for public, matches in self.exports.items():
            if len(matches) == 1:
                impl, loc = next(iter(matches))
                exports[public] = dict(impl=impl, file=loc[0], row=loc[1], col=loc[2], last=loc[3])
                if loc in self.wrappers:
                    exports[public]["macro"] = self.wrappers[loc]
        # Load only the first-letter buckets needed by the expanded function.
        buckets = defaultdict(dict)
        for name, locations in self.symbols.items():
            buckets[name[0].lower()][name] = sorted(locations)
        for letter, entries in buckets.items():
            (root / f"symbols-{letter}.json").write_text(json.dumps(entries))
        (root / "exports.json").write_text(json.dumps(exports, sort_keys=True))


def download(url, dest, limit):
    subprocess.run(["curl", "--disable", "-fsS", "--proto", "=https", "--max-filesize", str(limit),
                    "--connect-timeout", "10", "--max-time", "120", "-o", str(dest), url], check=True)


def checksum(bundle):
    # Only use the official bundle's digest. This is not Sigstore signature verification.
    digest = json.loads(bundle.read_bytes())["messageSignature"]["messageDigest"]
    value = base64.b64decode(digest["digest"], validate=True)
    if digest["algorithm"] != "SHA2_256" or len(value) != 32:
        raise ValueError("invalid CPython SHA-256")
    return value.hex()


def release(version, folder):
    base = re.match(r"3\.\d+\.\d+", version)[0]
    url = f"https://www.python.org/ftp/python/{base}/Python-{version}"
    bundle = folder / "python.sigstore"
    try:
        download(url + ".tar.xz.sigstore", bundle, 256000)
    except subprocess.CalledProcessError as error:
        if error.returncode != 22:
            raise
        # Older releases predate Sigstore. Read only a SHA-256 for the exact
        # python.org URL in python-build's recipe, never run the recipe.
        recipe = folder / "checksums.txt"
        download("https://raw.githubusercontent.com/pyenv/pyenv/master/plugins/python-build/"
                 f"share/python-build/{version}", recipe, 256000)
        for extension in (".tar.xz", ".tgz"):
            match = re.search(re.escape(url + extension) + r"#([0-9a-f]{64})\b", recipe.read_text())
            if match:
                return url + extension, match[1]
        raise ValueError("no matching CPython checksum")
    return url + ".tar.xz", checksum(bundle)


def build(archive, root, version, sha256):
    prefix = f"Python-{version}/"
    matched = False
    with archive.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != sha256:
            raise ValueError("CPython SHA-256 mismatch")
        stream.seek(0)
        index = Index()
        with tarfile.open(fileobj=stream, mode="r|*") as tar:
            for member in tar:
                if not member.name.startswith(prefix):
                    continue
                path = member.name.removeprefix(prefix)
                if not member.isfile() or not re.fullmatch(r"(?:Include|Objects|Modules|Python)/[\w./-]+\.[ch]", path):
                    continue
                if ".." in path.split("/") or "/clinic/" in path or "/_test" in path:
                    continue
                data = tar.extractfile(member).read()
                if path == "Include/patchlevel.h":
                    matched = bool(re.search(rb'(?m)^#define\s+PY_VERSION\s+"' + re.escape(version.encode()) + rb'"', data))
                target = root / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(data)
                target.chmod(0o444)
                index.add(path, data.decode("utf-8", "replace"))
        if not matched or not index.exports:
            raise ValueError("CPython source version mismatch or empty index")
        index.write(root)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("cache", type=Path)
    parser.add_argument("version")
    args = parser.parse_args()
    if not re.fullmatch(r"3\.[0-9]+\.[0-9]+(?:(?:a|b|rc)[0-9]+)?", args.version):
        parser.error("expected a CPython release version")
    root = args.cache / f"v{args.version}-index-1"
    if (root / "exports.json").is_file():
        return
    args.cache.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.cache) as tmp:
        stage = Path(tmp) / "index"
        stage.mkdir()
        archive = Path(tmp) / "python.tar"
        url, sha256 = release(args.version, Path(tmp))
        download(url, archive, 64000000)
        build(archive, stage, args.version, sha256)
        if not (root / "exports.json").is_file():
            stage.rename(root)


if __name__ == "__main__":
    main()
