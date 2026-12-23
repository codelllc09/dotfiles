"""Run with Python 3.11+ and -I. No network, source archive or Neovim required."""

import json
import os
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

directory = Path(__file__).resolve().parents[2] / ".config/nvim/lua/reading/cpython"
worker = runpy.run_path(str(directory / "index.py"))
environment = runpy.run_path(str(directory / "environment.py"))


class Interpreter(unittest.TestCase):
    def test_switch(self):
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, {}, clear=True):
            root = Path(folder)
            case = {"root": folder, "directory": str(root / "src")}
            (root / "src").mkdir()
            select = environment["select"]
            initial = select(case)
            project = root / ".venv"
            binary = "Scripts/python.exe" if os.name == "nt" else "bin/python"
            project.mkdir()
            (project / "pyvenv.cfg").write_text("implementation = CPython")
            self.assertEqual(select(case), (project / binary, True))
            os.environ["VIRTUAL_ENV"] = "/active"
            self.assertEqual(select(case)[0], Path("/active") / binary)
            case["pythonPath"] = "${workspaceFolder}/.venv/bin/python"
            self.assertEqual(select(case), (project / "bin/python", True))
            (root / "pyproject.toml").write_text('[tool.pyright]\nvenvPath="."\nvenv="other"')
            self.assertEqual(select(case), (root / "other" / binary, True))
            (root / "pyrightconfig.json").write_text('{// local\n"venvPath":".", "venv":"test",}')
            self.assertEqual(select(case), (root / "test" / binary, True))
            for file in ("pyrightconfig.json", "pyproject.toml", ".venv/pyvenv.cfg"):
                (root / file).unlink()
            del os.environ["VIRTUAL_ENV"], case["pythonPath"]
            self.assertEqual(select(case), initial)

    @unittest.skipUnless(os.name == "nt", "Windows venv")
    def test_windows_venv(self):
        with tempfile.TemporaryDirectory() as folder, patch("subprocess.check_output") as run:
            project = Path(folder) / ".venv"
            exe = project / "Scripts/python.exe"
            exe.parent.mkdir(parents=True)
            exe.touch()
            config = project / "pyvenv.cfg"
            config.write_text("version = 3.12.7\n")
            self.assertEqual(environment["select"]({"directory": folder, "pythonPath": str(exe)}), (exe, True))
            self.assertEqual(environment["version_of"](exe, True), "3.12.7")
            config.write_text("implementation = CPython\nversion_info = 3.13.3.final.0\n")
            self.assertEqual(environment["version_of"](exe, True), "3.13.3")
            for text in ("version = 3.13\n", "implementation = PyPy\nversion = 3.10.14\n"):
                config.write_text(text)
                with self.assertRaises(ValueError):
                    environment["version_of"](exe, True)
            run.assert_not_called()

    def test_project_interpreter_is_not_executed(self):
        with tempfile.TemporaryDirectory() as folder, patch("subprocess.check_output") as run:
            exe = Path(folder) / "bin/python"
            exe.parent.mkdir()
            exe.write_text("unexpected executable")
            exe.chmod(0o700)
            with self.assertRaises(ValueError):
                environment["version_of"](exe, True)
            run.assert_not_called()


class SourceIndex(unittest.TestCase):
    def test_discovery(self):
        index = worker["Index"]()
        index.add("Objects/widget.c", """
/*[clinic input]
widget.push as hidden -> int
[clinic start generated code]*/
static int
hidden_impl(void)
/*[clinic end generated code: sample]*/
{
    return 1;
}
static int
different(void)
{
    return 2;
}
#define WIDGET_EXTRA_METHODDEF   \\
    {"extra", _PyCFunction_CAST(different), METH_O, NULL},
static PyMethodDef methods[] = {
    WIDGET_EXTRA_METHODDEF
};
PyTypeObject Widget = {
    PyVarObject_HEAD_INIT(NULL, 0)
    "widget",
    .tp_methods = methods,
    .tp_new = different,
};
""")
        index.add("Modules/sample.c", """
static int
different(void)
{
    return 0;
}
static PyMethodDef methods[] = {
    {"push", different, METH_O, NULL},
};
static struct PyModuleDef module = {
    PyModuleDef_HEAD_INIT,
    .m_name = "sample",
    .m_methods = methods,
};
""")
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            index.write(root)
            items = json.loads((root / "exports.json").read_text())
            self.assertEqual(items["builtins.widget.push"]["impl"], "hidden_impl")
            self.assertEqual(items["builtins.widget.extra"]["file"], "Objects/widget.c")
            self.assertEqual(items["builtins.widget.__new__"]["impl"], "different")
            self.assertEqual(items["sample.push"]["file"], "Modules/sample.c")
            locations = json.loads((root / "symbols-d.json").read_text())["different"]
            self.assertEqual(len(locations), 2)
            self.assertTrue(all(loc[4] for loc in locations))

    def test_invalid_archive(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            archive = root / "invalid.tar.xz"
            archive.write_bytes(b"not a CPython release")
            with self.assertRaisesRegex(ValueError, "SHA-256"):
                worker["build"](archive, root, "3.12.7", "0"*64)
            self.assertEqual(list(root.iterdir()), [archive])

    def test_legacy_checksum_is_bound_to_exact_url(self):
        url = "https://www.python.org/ftp/python/3.8.10/Python-3.8.10.tar.xz"

        def download(address, file, limit):
            if address.endswith(".sigstore"):
                raise subprocess.CalledProcessError(22, "curl")
            file.write_text(url + "#" + "a" * 64)

        release = worker["release"]
        with tempfile.TemporaryDirectory() as folder, patch.dict(release.__globals__, download=download):
            self.assertEqual(release("3.8.10", Path(folder)), (url, "a" * 64))
            with self.assertRaises(ValueError):
                release("3.8.11", Path(folder))


if __name__ == "__main__":
    unittest.main()
