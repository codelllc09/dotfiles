"""Resolve TypeScript's lib.*.d.ts through Node's actual embedded V8."""
import json
import os
import re
import shutil
import subprocess
from collections import defaultdict
from pathlib import Path

from source_index import extract, fetch, verified


def project_version(folders):
    for folder in map(Path, folders):
        for name in ("deno.json", "deno.jsonc", "bun.lock", "bun.lockb"):
            if (folder / name).is_file():
                return False
        for name in (".nvmrc", ".node-version"):
            if (folder / name).is_file():
                return (folder / name).read_text().strip().removeprefix("v")
        if (folder / ".tool-versions").is_file():
            match = re.search(r"^nodejs\s+v?(\S+)", (folder / ".tool-versions").read_text(), re.M)
            if match:
                return match[1]
        if (folder / "package.json").is_file():
            version = json.loads((folder / "package.json").read_text()).get("volta", {}).get("node")
            if version:
                return version.removeprefix("v")
    return ""


def detect(request):
    pin = project_version(request["folders"])
    if pin is False or (pin and not re.fullmatch(r"\d+(?:\.\d+){0,2}", pin)):
        return None
    # Never execute a project package, startup script or NODE_OPTIONS hook.
    candidates = [shutil.which("node")]
    if pin:
        versions = Path(os.getenv("NVM_DIR", str(Path.home() / ".nvm"))) / "versions/node"
        if versions.is_dir():
            matched = [p for p in versions.iterdir() if re.fullmatch(r"v\d+\.\d+\.\d+", p.name)
                       and (p.name[1:] + ".").startswith(pin + ".")]
            matched.sort(key=lambda p: tuple(map(int, p.name[1:].split("."))), reverse=True)
            candidates.extend(p / "bin/node" for p in matched)
        candidates.append("/usr/bin/node")
    code = ("JSON.stringify({version:process.versions.node,v8:process.versions.v8,"
            "intl:!!process.config.variables.v8_enable_i18n_support})")
    for path in candidates:
        if not path or not Path(path).is_file():
            continue
        exe = Path(path).resolve()
        if any(exe.is_relative_to(folder) for folder in request["folders"]):
            continue
        try:
            info = json.loads(subprocess.check_output([str(exe), "-p", code], cwd="/", timeout=2,
                                                       env={"PATH": os.environ["PATH"]}))
        except (subprocess.SubprocessError, OSError, ValueError):
            continue
        version, v8 = info["version"], info["v8"].split("-")[0]
        if not re.fullmatch(r"\d+\.\d+\.\d+", version) or not re.fullmatch(r"\d+(?:\.\d+){3}", v8):
            continue
        if not pin or (version + ".").startswith(pin + "."):
            return dict(key=f"node-{version}-v8-{v8}-{int(info['intl'])}", version=version,
                        label=f"Node {version} · V8 {v8}", v8=v8, intl=info["intl"])
    return None


def enabled(text, intl):
    # Keep source line numbers intact while selecting V8_INTL_SUPPORT branches.
    stack = []
    for line in text.splitlines(True):
        if line.startswith("#if"):
            match = re.match(r"#(ifdef|ifndef)\s+V8_INTL_SUPPORT\b", line)
            stack.append((match[1] == "ifdef") == intl if match else None)
        elif line.startswith("#else") and stack and stack[-1] is not None:
            stack[-1] = not stack[-1]
        elif line.startswith("#endif") and stack:
            stack.pop()
        yield "\n" if False in stack else line


def location(dest, path, text, match, kind):
    row = text.count("\n", 0, match.start(1)) + 1
    col = match.start(1) - text.rfind("\n", 0, match.start(1)) - 1
    return str(path.relative_to(dest)), row, col, match[1], kind


def exports(dest, intl):
    root = dest / "deps/v8/src"
    source = (root / "init/bootstrapper.cc").read_text()
    bindings = defaultdict(set)
    # Join registration and implementation by the builtin ID, not a JS name
    # alone. Different prototype objects may implement the very same method.
    for name, target in re.findall(r'"(\w+)"\s*,\s*Builtin::k(\w+)', "".join(enabled(source, intl))):
        base = target.removesuffix("Intl")
        if not base.lower().endswith(name.lower()):
            continue
        owner = base[:-len(name)].removesuffix("Prototype")
        if owner:
            bindings[target].add(owner + "." + name)
    found = defaultdict(set)
    for path in (root / "builtins").rglob("*"):
        if path.suffix not in (".cc", ".tq"):
            continue
        text = "".join(enabled(path.read_text(), intl))
        pattern = (r"^(?:transitioning |javascript )*builtin\s+(\w+)\s*\(" if path.suffix == ".tq"
                   else r"^(?:TF_|CPP_)?BUILTIN\((\w+)[^)]*\)\s*\{")
        for body in re.finditer(pattern, text, re.M):
            for key in bindings.get(body[1], ()):
                found[key].add(location(dest, path, text, body, "Torque" if path.suffix == ".tq" else "C++"))
    # @types/node declarations for public CommonJS library exports.
    for path in (dest / "lib").rglob("*.js"):
        module = path.relative_to(dest / "lib").with_suffix("").as_posix()
        text = path.read_text()
        tables = re.findall(r"^module\.exports\s*=\s*(?:\w+\s*=\s*)?\{(.*?)^\};", text, re.M | re.S)
        names = set(re.findall(r"^  (\w+)\s*,", "\n".join(tables), re.M))
        for body in re.finditer(r"^(?:async )?function\s+(\w+)\s*\(", text, re.M):
            if body[1] in names:
                found["node:" + module + "." + body[1]].add(location(dest, path, text, body, "JavaScript"))
    return {key: next(iter(values)) for key, values in found.items() if len(values) == 1}


def members(path):
    return (path in ("deps/v8/src/init/bootstrapper.cc", "deps/v8/include/v8-version.h", "src/node_version.h")
            or path.startswith("deps/v8/src/builtins/") and path.endswith((".cc", ".tq"))
            or path.startswith("deps/v8/src/objects/") and path.endswith((".cc", ".h"))
            or path.startswith("lib/") and not path.startswith("lib/internal/") and path.endswith(".js"))


def header_version(path, keys):
    text = path.read_text()
    return ".".join(re.search(r"^#define\s+" + key + r"\s+(\d+)", text, re.M)[1] for key in keys)


def build(env, stage, dest):
    version = env["version"]
    name = f"node-v{version}"
    url = f"https://nodejs.org/dist/v{version}/"
    checksums = fetch(url + "SHASUMS256.txt", 500000).decode()
    match = re.search(r"^([a-f0-9]{64})\s+" + re.escape(name + ".tar.xz") + "$", checksums, re.M)
    if not match:
        raise ValueError("missing Node checksum")
    archive = verified(url + name + ".tar.xz", match[1], stage, 140000000)
    extract(archive, dest, name + "/", members, 45000000)
    node = header_version(dest / "src/node_version.h", ["NODE_MAJOR_VERSION", "NODE_MINOR_VERSION", "NODE_PATCH_VERSION"])
    v8 = header_version(dest / "deps/v8/include/v8-version.h",
                        ["V8_MAJOR_VERSION", "V8_MINOR_VERSION", "V8_BUILD_NUMBER", "V8_PATCH_LEVEL"])
    if node != version or v8 != env["v8"]:
        raise ValueError("Node/V8 version mismatch")
    return exports(dest, env["intl"])
