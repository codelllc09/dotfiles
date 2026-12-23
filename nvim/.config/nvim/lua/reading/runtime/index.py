"""Create one immutable source index on demand. Never execute downloaded code."""
import bisect
import hashlib
import json
import os
import re
import subprocess
import sys
import tarfile
import tempfile
from collections import defaultdict
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))


def probe_env():
    # Windows runtimes need SystemRoot. Keep NODE_OPTIONS and LUA_INIT out.
    env = {"PATH": os.environ["PATH"]}
    if os.name == "nt":
        env["SystemRoot"] = os.environ["SystemRoot"]
    return env


def fetch(url, limit, path=None):
    cmd = ["curl", "--disable", "--proto", "=https", "--max-filesize", str(limit),
           "--connect-timeout", "10", "--max-time", "150", "-fsS"]
    if path:
        cmd += ["-o", str(path)]
    return subprocess.check_output(cmd + [url])


def verified(url, digest, stage, limit):
    archive = stage / "archive"
    fetch(url, limit, archive)
    with archive.open("rb") as stream:
        if hashlib.file_digest(stream, "sha256").hexdigest() != digest:
            raise ValueError("source checksum mismatch")
    return archive


def extract(archive, dest, prefix, wanted, budget):
    """Only ordinary source files under the expected release directory."""
    with tarfile.open(archive, "r|*") as tar:
        for member in tar:
            if not member.isfile() or not member.name.startswith(prefix):
                continue
            path = member.name[len(prefix):]
            if not re.fullmatch(r"[\w.+/-]+", path) or path.startswith("/") or ".." in path.split("/"):
                continue
            if not wanted(path):
                continue
            budget -= member.size
            if budget < 0:
                raise ValueError("source size limit exceeded")
            target = dest / path
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open("xb") as out:
                out.write(tar.extractfile(member).read())
            target.chmod(0o444)


DEFINITION = re.compile(
    r"^(?:[\w:*<>]+[ \t]+)*\**((?:\w+::)*\w+)[ \t]*\((?:[^;{}()#]|\([^;{}()]*\))*\)\s*(?:const\s*)?\{", re.M
)
TORQUE = re.compile(r"^(?:transitioning |javascript )*(?:builtin|macro)\s+(\w+)\s*\([^;{}]*\{", re.M)
JAVASCRIPT = re.compile(r"^(?:async )?function\s+(\w+)\s*\(", re.M)
STUB = re.compile(r"^\s*stub_warning\s*\(", re.M)


def is_static(text, start, end):
    previous = text.rfind("\n", 0, max(start - 1, 0)) + 1
    return bool(re.search(r"\bstatic\b[^;{}]*$", text[previous:end]))


def helpers(dest):
    """Only load the buckets relevant to the function that is expanded."""
    buckets = defaultdict(lambda: defaultdict(list))
    for file in dest.rglob("*"):
        if file.suffix not in (".h", ".c", ".cc", ".tq", ".js"):
            continue
        rel = file.relative_to(dest).as_posix()
        text = file.read_text(errors="replace")
        if STUB.search(text):
            continue
        lines = [0] + [m.end() for m in re.finditer("\n", text)]
        pattern = {".tq": TORQUE, ".js": JAVASCRIPT}.get(file.suffix, DEFINITION)
        for match in pattern.finditer(text):
            name = match[1]
            row = bisect.bisect(lines, match.start(1))
            private = file.suffix in (".c", ".cc") and is_static(text, match.start(), match.start(1))
            if name.isascii() and not name[0].isdigit():
                buckets[name[0].lower()][name].append([rel, row, match.start(1) - lines[row - 1], name,
                                                        file.suffix[1:], private])
    for letter, bucket in buckets.items():
        (dest / ("helpers-" + letter + ".json")).write_text(json.dumps(bucket, separators=(",", ":")))


def run():
    # The helper is entered in isolated mode. All imports here are local or stdlib.
    kind = sys.argv[1]
    if kind not in {"lua", "libc", "node"}:
        raise ValueError("unknown runtime")
    adapter = __import__("read_" + kind)
    request = json.load(sys.stdin)
    if len(sys.argv) == 2:
        return adapter.detect(request)
    key = request["key"]
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9._+-]*", key):
        raise ValueError("invalid runtime key")
    cache = Path(sys.argv[2])
    root = cache / key
    cache.mkdir(mode=0o700, parents=True, exist_ok=True)
    if not (root / "index.json").is_file():
        with tempfile.TemporaryDirectory(dir=cache) as temp:
            stage = Path(temp)
            dest = stage / "source"
            dest.mkdir()
            exports = adapter.build(request, stage, dest)
            if not exports:
                raise ValueError("empty runtime index")
            helpers(dest)
            (dest / "index.json").write_text(json.dumps(exports, sort_keys=True, separators=(",", ":")))
            try:
                dest.rename(root)
            except OSError:
                if not (root / "index.json").is_file():
                    raise
    return {"key": key}


if __name__ == "__main__":
    sys.modules["source_index"] = sys.modules[__name__]
    try:
        print(json.dumps(run()))
    except (OSError, ValueError, KeyError, subprocess.SubprocessError, tarfile.TarError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
