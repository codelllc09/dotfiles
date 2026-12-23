"""Resolve a buffer's interpreter independently of the Python running this helper."""
import json
import os
import re
import shutil
import subprocess
import sys
import tomllib
from pathlib import Path


def project_options(directory):
    config = directory / "pyrightconfig.json"
    if config.is_file():
        # Pyright allows comments and trailing commas. Leave quoted paths intact.
        text = config.read_text(encoding="utf-8-sig")
        string = r'"(?:\\.|[^"\\])*"'
        text = re.sub(string + r"|//[^\n]*|/\*.*?\*/", lambda m: m[0] if m[0][0] == '"' else "", text, flags=re.S)
        return json.loads(re.sub(string + r"|,(?=\s*[}\]])", lambda m: m[0] if m[0] != "," else "", text))
    project = directory / "pyproject.toml"
    if project.is_file():
        with project.open("rb") as stream:
            return tomllib.load(stream).get("tool", {}).get("pyright", {})
    return {}


def interpreter(folder):
    if os.name == "nt":
        return folder / ("python.exe" if (folder / "python.exe").is_file() else "Scripts/python.exe")
    return folder / "bin/python"


def select(request):
    start = Path(request["directory"])
    root = Path(request.get("root") or start)
    project_env = None
    for directory in (start, *start.parents):
        options = project_options(directory)
        base = options.get("venvPath") or request.get("venvPath")
        if options.get("venv") and base:
            base = Path(base.replace("${workspaceFolder}", str(root))).expanduser()
            return interpreter(directory / base / options["venv"]), True
        if project_env is None and (directory / ".venv/pyvenv.cfg").is_file():
            project_env = interpreter(directory / ".venv")
        if directory == root or root not in start.parents:
            break

    explicit = request.get("pythonPath")
    if explicit:
        path = Path(explicit.replace("${workspaceFolder}", str(root))).expanduser()
        if "/" not in explicit and os.sep not in explicit:
            path = Path(shutil.which(explicit) or "")
        return root / path, not path.is_absolute() or path.is_relative_to(root)
    active = os.getenv("VIRTUAL_ENV") or os.getenv("CONDA_PREFIX")
    if active:
        path = interpreter(Path(active))
        return path, path.is_relative_to(root)
    if project_env:
        return project_env, True
    path = Path(shutil.which("python") or shutil.which("python3") or "")
    return path, not path.is_absolute() or path.is_relative_to(root)


def version_of(path, project):
    exe = path.resolve(strict=True)
    if not exe.is_file() or not os.access(exe, os.X_OK):
        raise ValueError("interpreter unavailable")
    # Project files may point to arbitrary programs. Never run an executable
    # discovered there. A normal uv venv links to its installed interpreter.
    if project and os.name == "nt":
        # Windows venv uses a launcher. Only read metadata, never run a project binary.
        config = exe.parent.parent / "pyvenv.cfg"
        if exe.name.lower() == "python.exe" and exe.parent.name.lower() == "scripts" and config.is_file():
            text = config.read_text(encoding="utf-8-sig")
            implementation = re.search(r"^implementation\s*=\s*(\S+)", text, re.M)
            if implementation and implementation[1].lower() != "cpython":
                raise ValueError("unknown implementation")
            match = re.search(r"^version(?:_info)?\s*=\s*(3\.\d+\.\d+(?:(?:a|b|rc)\d+)?)(?:\.final\.0)?\s*$", text, re.M)
            if match:
                return match[1]
        raise ValueError("no exact CPython version in project metadata")
    if project and not re.fullmatch(r"python(?:3(?:\.\d+)?t?)?", exe.name):
        raise ValueError("unknown implementation")
    if project and exe.parent not in (Path("/usr/bin"), Path("/usr/local/bin")):
        includes = list((exe.parent.parent / "include").glob("python3.*/patchlevel.h"))
        if len(includes) == 1:
            match = re.search(r'^#define\s+PY_VERSION\s+"(3\.\d+\.\d+(?:(?:a|b|rc)\d+)?)"', includes[0].read_text(), re.M)
            if match:
                return match[1]
        raise ValueError("no exact CPython version in installed headers")
    code = "import sys; print(sys.version.split()[0] if sys.implementation.name=='cpython' else '')"
    return subprocess.check_output([str(exe), "-I", "-S", "-c", code], text=True, timeout=2).strip()


if __name__ == "__main__":
    request = json.load(sys.stdin)
    path, project = select(request)
    print(json.dumps({"version": version_of(path, project), "path": str(path)}))
