"""LuaJIT rolling releases and PUC Lua source registrations."""
import datetime
import json
import re
import shutil
import subprocess
from pathlib import Path

from source_index import extract, fetch, probe_env, verified


def detect(request):
    # Neovim uses its own LuaJIT. A project selecting another Lua VM needs its
    # actual executable, not the language server's major/minor declaration.
    setting = ""
    for folder in request.get("folders", []):
        for name in (".luarc.json", ".luarc.jsonc"):
            config = Path(folder) / name
            if config.is_file():
                string = r'"(?:\\.|[^"\\])*"'
                text = re.sub(string + r"|//[^\n]*|/\*.*?\*/", lambda m: m[0] if m[0][0] == '"' else "",
                              config.read_text(), flags=re.S)
                opts = json.loads(re.sub(string + r"|,(?=\s*[}\]])", lambda m: m[0] if m[0] != "," else "", text))
                setting = opts.get("runtime.version") or opts.get("runtime", {}).get("version") or ""
                break
        if setting:
            break
    embedded = request["embedded"]
    if not setting and request.get("nvim"):
        label = embedded
    else:
        if not setting and not shutil.which("lua"):
            setting = request.get("setting", "")
        if setting and not re.fullmatch(r"Lua(?:JIT| \d+\.\d+)", setting):
            return None
        target = setting.removeprefix("Lua ")
        exe = shutil.which("luajit" if setting == "LuaJIT" else "lua" + target) or shutil.which("lua")
        if not exe:
            return None
        if any(Path(exe).resolve().is_relative_to(folder) for folder in request.get("folders", [])):
            return None
        output = subprocess.check_output([str(Path(exe).resolve()), "-v"], cwd="/", stderr=subprocess.STDOUT, timeout=3,
                                         env=probe_env()).decode()
        label = " ".join(output.split()[:2])
        if setting and not (label + ".").startswith(setting + (" " if setting == "LuaJIT" else ".")):
            return None
    name, version = label.split()
    if name not in ("Lua", "LuaJIT") or not re.fullmatch(r"\d+\.\d+\.\d+(?:-beta\d+)?", version):
        return None
    arch = request["arch"]
    return dict(key=f"{name}-{version}-{arch}", label=label, name=name, version=version, arch=arch)


def luajit(version, stage, dest, arch):
    major, minor, suffix = version.split(".")
    ref = "v" + version
    rolling = suffix.isdigit() and len(suffix) >= 9
    if rolling:
        time = datetime.datetime.fromtimestamp(int(suffix), datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        url = f"https://api.github.com/repos/LuaJIT/LuaJIT/commits?sha=v{major}.{minor}&until={time}&per_page=1"
        commits = json.loads(fetch(url, 300000))
        if not commits or commits[0]["commit"]["committer"]["date"] != time:
            raise ValueError("no matching LuaJIT revision")
        ref = commits[0]["sha"]
        if not re.fullmatch(r"[0-9a-f]{40}", ref):
            raise ValueError("invalid revision")
    archive = stage / "archive"
    fetch("https://codeload.github.com/LuaJIT/LuaJIT/tar.gz/" + ref, 8000000, archive)
    vm = f"src/vm_{arch}.dasc"
    extract(archive, dest, "LuaJIT-" + ref.removeprefix("v") + "/",
            lambda p: p in (vm, ".relver") or p.startswith("src/") and p.endswith((".c", ".h")), 16000000)
    if rolling and (dest / ".relver").read_text().strip() != suffix:
        raise ValueError("LuaJIT release mismatch")
    return vm


def asm_locations(dest, vm):
    locations = {}
    if not (dest / vm).is_file():
        return locations
    macros = {}
    macro = argument = None
    for row, line in enumerate((dest / vm).read_text().splitlines(), 1):
        code = line.partition("|")[2].strip()
        declaration = re.match(r"\.macro\s+([\w.]+)(?:,\s*(\w+))?", code)
        if declaration:
            macro, argument = declaration.groups()
            if ".endmacro" in code:
                macro = None
        elif code.startswith(".endmacro"):
            macro = None
        match = re.match(r"\.ffunc\w*\s+(\w+)(\s+\.\.)?", code)
        if match and macro and match[2]:
            macros[macro] = match[1]
        elif match and macro and match[1] == argument:
            macros[macro] = ""
        if macro:
            continue
        call = re.match(r"([.\w]+)\s+(\w+)", code)
        if call and (call[1] in macros or match):
            key = macros.get(call[1], "") + call[2]
            locations[key] = [vm, row, line.index(code) + call.start(2), call[2], "DynASM"]
    return locations


def jit_exports(dest, vm):
    asm = asm_locations(dest, vm)
    helpers = {}
    for file in (dest / "src").glob("lj_*.c"):
        for row, line in enumerate(file.read_text(errors="replace").splitlines(), 1):
            match = re.match(r"^[\w *]*?\b(lj_\w+)\(", line)
            if match and not line[0].isspace() and ";" not in line:
                helpers[match[1]] = [file.relative_to(dest).as_posix(), row, match.start(1), match[1], "C"]
    entries = {}
    for file in (dest / "src").glob("lib_*.c"):
        module = ""
        for row, line in enumerate(file.read_text().splitlines(), 1):
            scope = re.match(r"#define LJLIB_MODULE_(\w+)", line)
            if scope:
                module = scope[1]
            match = re.match(r"LJLIB_(CF|ASM_?|LUA)\((\w+)\)", line)
            if not match:
                continue
            kind, name = match.groups()
            prefix = module + "_"
            public = module.replace("_", ".") + "." + name[len(prefix):] if name.startswith(prefix) else name
            loc = [file.relative_to(dest).as_posix(), row, match.start(2), name, kind]
            if kind.startswith("ASM"):
                helper = re.search(r"\bIRCALL_(\w+)", line)
                if helper and helper[1] in helpers:
                    loc = helpers[helper[1]]
                elif name in asm:
                    loc = asm[name]
                elif kind == "ASM_":
                    continue
                else:
                    loc[4] = "C 回退"
            entries[public] = loc
    return entries


def lua_exports(dest):
    entries = {}
    for file in (dest / "src").glob("*.c"):
        text = file.read_text(errors="replace")
        opens = list(re.finditer(r"\bluaopen_(\w+)\s*\([^)]*\)\s*\{([^}]+)", text))
        for table in re.finditer(r"luaL?_[Rr]eg\s+(\w+)\s*\[\]\s*=\s*\{(.*?)\n\};", text, re.S):
            owners = [m[1] for m in opens if re.search(r"\b" + table[1] + r"\b", m[2])]
            if len(owners) != 1:
                continue
            prefix = "" if owners[0] == "base" else owners[0] + "."
            for public, impl in re.findall(r'\{\s*"(\w+)"\s*,\s*(\w+)', table[2]):
                body = re.search(r"^static\s+int\s+(" + impl + r")\s*\([^)]*\)\s*\{", text, re.M)
                if body:
                    row = text.count("\n", 0, body.start(1)) + 1
                    col = body.start(1) - text.rfind("\n", 0, body.start(1)) - 1
                    entries[prefix + public] = [file.relative_to(dest).as_posix(), row, col, impl, "C"]
    return entries


def build(env, stage, dest):
    version = env["version"]
    if env["name"] == "LuaJIT":
        return jit_exports(dest, luajit(version, stage, dest, env["arch"]))
    name = "lua-" + version
    url = "https://www.lua.org/ftp/"
    listing = fetch(url, 500000).decode()
    digest = re.search(re.escape(name) + r'\.tar\.gz".*?\b([a-f0-9]{64})\b', listing, re.S)
    if not digest:
        raise ValueError("missing Lua checksum")
    archive = verified(url + name + ".tar.gz", digest[1], stage, 4000000)
    extract(archive, dest, name + "/", lambda p: p.startswith("src/") and p.endswith((".c", ".h")), 8000000)
    return lua_exports(dest)
