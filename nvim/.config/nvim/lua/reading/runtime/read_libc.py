"""Match glibc's public ABI to the portable source and its aliases."""
import hashlib
import json
import os
import platform
import re
import subprocess
from collections import defaultdict
from pathlib import Path

from source_index import STUB, extract, fetch, is_static


def detect(request):
    if not Path("/proc/self/maps").is_file():
        return None
    # Only infer host libc for native targets. A cross compiler or a custom
    # sysroot does not identify the ABI of the machine running Neovim.
    for folder in request.get("folders", []):
        for filename in ("compile_flags.txt", "compile_commands.json", "build/compile_commands.json", ".clangd"):
            path = Path(folder) / filename
            if not path.is_file():
                continue
            if path.stat().st_size > 4000000:
                return None
            flags = path.read_text(errors="replace")
            if filename.endswith(".json"):
                entries = json.loads(flags)
                flags = "\n".join(entry.get("command") or " ".join(entry.get("arguments", []))
                                  for entry in entries
                                  if str((Path(entry.get("directory", "")) / entry["file"]).resolve()) == request["path"])
            flags = flags.replace(platform.machine() + "-linux-gnu-", "")
            if re.search(r"(?:sysroot|-nostd(?:inc|lib)|-target[ =]|-m(?:32|x32)\b|musl|mingw|android|\w+-linux-gnu-)", flags):
                return None
    name, version = os.confstr("CS_GNU_LIBC_VERSION").split()
    if name != "glibc" or not re.fullmatch(r"\d+\.\d+(?:\.\d+)?", version):
        return None
    lib = next((line.split()[-1] for line in Path("/proc/self/maps").read_text().splitlines()
                if line.endswith("/libc.so.6")), None)
    if not lib:
        return None
    arch = platform.machine()
    with open(lib, "rb") as stream:
        abi = hashlib.file_digest(stream, "sha256").hexdigest()[:16]
    return dict(key=f"glibc-{version}-{arch}-{abi}", version=version, label=f"glibc {version}", lib=lib)


def members(path):
    if path in ("version.h", "include/features.h"):
        return True
    if not path.endswith((".c", ".h")):
        return False
    if path.startswith("sysdeps/unix/sysv/linux/") and "/" in path.split("linux/", 1)[1]:
        return False
    if path.startswith("sysdeps/") and not path.startswith(("sysdeps/generic/", "sysdeps/posix/",
                                                            "sysdeps/unix/sysv/linux/")):
        return False
    if path.startswith(("benchtests/", "support/", "localedata/", "iconvdata/", "conform/", "manual/",
                        "hurd/", "mach/", "htl/", "nscd/")):
        return False
    return not re.search(r"^(?:test|tst|bug-|bench-)|test\d*\.c$", Path(path).name)


FUNCTION = re.compile(r"^(?:[\w*]+[ \t]+)*\**(\w+)[ \t]*\((?:[^;{}()#]|\([^;{}()]*\))*\)\s*\{", re.M)
ALIAS = re.compile(r"^\w*?(?:alias|versioned_symbol)\s*\(\s*(?:\w+,\s*(?=\w+,\s*\w+,\s*GLIBC_))?"
                   r"(\w+)\s*,\s*(\w+)\s*[,)]", re.M)


def exports(dest, symbols):
    found = defaultdict(set)
    support = {}
    for path in dest.rglob("*.c"):
        text = path.read_text(errors="replace")
        rel = path.relative_to(dest).as_posix()
        # A symbol whose implementation differs per architecture has a generic
        # reference body. Do not claim to know the compiler/IFUNC runtime choice.
        if STUB.search(text) or not members(rel):
            continue
        macros = dict(re.findall(r"^#\s*define[ \t]+(\w+)[ \t]+(\w+)\s*$", text, re.M))
        aliases = defaultdict(set)
        for private, public in ALIAS.findall(text):
            aliases[private].add(public)
        for match in FUNCTION.finditer(text):
            if is_static(text, match.start(), match.start(1)):
                continue
            impl = match[1]
            expanded = macros.get(impl, impl)
            names = {impl, expanded} | aliases[impl] | aliases[expanded]
            public = names & symbols.keys()
            for name in public:
                row = text.count("\n", 0, match.start(1)) + 1
                col = match.start(1) - text.rfind("\n", 0, match.start(1)) - 1
                loc = (rel, row, col, impl, "通用實現")
                found[name].add(loc)
                support[name, loc] = sum(symbols[s] == symbols[name] for s in public)
    result = {}
    for name, candidates in found.items():
        linux = {loc for loc in candidates if loc[0].startswith("sysdeps/unix/sysv/linux/")}
        candidates = linux or candidates
        # Conditional LFS aliases may share one implementation on this ABI.
        best = max(support[name, loc] for loc in candidates)
        candidates = {loc for loc in candidates if support[name, loc] == best}
        # Prefer the portable translation unit named for the public symbol.
        linked = [loc for loc in candidates if loc[3] != name and symbols.get(loc[3]) == symbols[name]]
        same = [loc for loc in candidates if Path(loc[0]).stem == name]
        if len(linked) == 1:
            result[name] = linked[0]
        elif len(same) == 1:
            result[name] = same[0]
        elif len(candidates) == 1:
            result[name] = next(iter(candidates))
    return result


def build(env, stage, dest):
    version = env["version"]
    filename = f"glibc-{version}"
    url = f"https://ftp.gnu.org/gnu/glibc/{filename}.tar.xz"
    archive = stage / "archive"
    keyring = stage / "gnu.gpg"
    fetch("https://ftp.gnu.org/gnu/gnu-keyring.gpg", 8000000, keyring)
    fetch(url + ".sig", 32000, stage / "signature")
    fetch(url, 48000000, archive)
    subprocess.run(["gpgv", "--keyring", str(keyring), str(stage / "signature"), str(archive)], check=True)
    extract(archive, dest, filename + "/", members, 110000000)
    if not re.search(r'^#define\s+VERSION\s+"' + re.escape(version) + '"', (dest / "version.h").read_text(), re.M):
        raise ValueError("glibc version mismatch")
    nm = subprocess.check_output(["nm", "-D", "--defined-only", env["lib"]], text=True, timeout=5)
    symbols = {name: addr for addr, name in re.findall(r"^([0-9a-f]+) [TWi] (\w+)@@", nm, re.M)}
    return exports(dest, symbols)
