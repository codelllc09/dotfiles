"""Offline tests. Run with Python 3.11+ and -I."""
import io
import json
import os
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / ".config/nvim/lua/reading/runtime"))
import index
sys.modules["source_index"] = index
import read_libc
import read_lua
import read_node


class Runtime(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.request = {"folders": [str(self.root)], "path": str(self.root / "probe.c")}

    def put(self, name, content):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        return path

    def test_lua_environment(self):
        case = dict(self.request, embedded="LuaJIT 2.1.1234567890", arch="x64", nvim=True)
        before = read_lua.detect(case)
        config = self.put(".luarc.jsonc", '{"runtime.version": "Lua 5.3", // VM\n}')
        with patch("shutil.which", return_value="/usr/bin/lua"), patch("subprocess.check_output") as run:
            run.return_value = b"Lua 5.3.7  Copyright"
            self.assertNotEqual(read_lua.detect(case)["key"], before["key"])
            run.return_value = b"Lua 5.4.1"
            self.assertIsNone(read_lua.detect(case))
            config.write_text('{"runtime.version":"../../local"}')
            self.assertIsNone(read_lua.detect(case))
            self.assertEqual(run.call_count, 2)
        config.unlink()
        self.assertEqual(read_lua.detect(case), before)

    def test_lua_tables(self):
        self.put("src/lib_gizmo.c", "#define LJLIB_MODULE_gizmo\nLJLIB_CF(gizmo_spin)\n{ return 0; }")
        self.assertEqual(read_lua.jit_exports(self.root, "unused")["gizmo.spin"][1], 2)
        self.put("src/other.c", 'static int do_it(lua_State *L) { return 0; }\n'
                 'static const luaL_Reg list[] = {{"twist", do_it},\n};\n'
                 'int luaopen_demo(lua_State *L) { luaL_newlib(L, list); }')
        self.assertEqual(read_lua.lua_exports(self.root)["demo.twist"][3], "do_it")

    def test_glibc_abi(self):
        self.put("private.c", "int\n__hidden (int n)\n{ return n; }\nweak_alias (__hidden, visible)\n"
                 "int missing(void) { return 0; }\n")
        matches = read_libc.exports(self.root, {"visible": "123"})
        self.assertEqual(list(matches), ["visible"])
        self.assertEqual(matches["visible"][1:4], (2, 0, "__hidden"))

    def test_libc_stub_and_macro(self):
        self.put("io/retrieve.c", "int retrieve(void) { return -1; }\nstub_warning (retrieve)\n")
        self.put("io/other.c", "static int\nretrieve(void) { return -1; }\n")
        self.assertFalse(read_libc.members("elf/restest2.c"))
        self.assertTrue(read_libc.members("nptl/pthread_testcancel.c"))
        self.assertFalse(read_libc.exports(self.root, {"retrieve": "123"}))
        index.helpers(self.root)
        helpers = json.loads((self.root / "helpers-r.json").read_text())
        self.assertTrue(all(loc[5] for loc in helpers["retrieve"]))
        file = "sysdeps/unix/sysv/linux/retrieve.c"
        self.put(file, "# define OP __fetch\nint OP(void) { return 1; }\nstatic_weak_alias (__fetch, retrieve)")
        self.assertEqual(read_libc.exports(self.root, {"retrieve": "123"})["retrieve"][0], file)

    def test_asm_macro(self):
        self.put("vm.dasc", "|.macro minmax, arg, op\n|.ffunc_1 arg\n|.endmacro\n| minmax sample, test")
        self.assertEqual(read_lua.asm_locations(self.root, "vm.dasc")["sample"][1:4], [4, 9, "sample"])

    def test_shared_abi(self):
        self.put("task.c", "int task(void) { return 1; }")
        self.put("wide.c", "int wide(void) { return 2; }\nweak_alias (wide, task)")
        same = read_libc.exports(self.root, {"task": "123", "wide": "123"})
        self.assertEqual(same["task"], same["wide"])
        other = read_libc.exports(self.root, {"task": "123", "wide": "456"})
        self.assertNotEqual(other["task"], other["wide"])

    def test_foreign_target(self):
        self.put("build/compile_commands.json", json.dumps([{
            "file": "./probe.c", "directory": str(self.root), "arguments": ["cc", "--sysroot=/other"]
        }]))
        self.assertIsNone(read_libc.detect(self.request))

    def test_node_environment(self):
        with patch("shutil.which", return_value=sys.executable), patch.dict(os.environ, NVM_DIR=str(self.root)), \
                patch("subprocess.check_output") as run:
            run.return_value = b'{"version":"27.5.3","v8":"17.1.2.3-node.1","intl":true}'
            before = read_node.detect(self.request)
            env = run.call_args.kwargs["env"]
            self.assertEqual(env["PATH"], os.environ["PATH"])
            self.assertEqual(set(env), {"PATH", "SystemRoot"} if os.name == "nt" else {"PATH"})
            if os.name == "nt":
                self.assertEqual(env["SystemRoot"], os.environ["SystemRoot"])
            pin = self.put(".nvmrc", "v26")
            self.assertIsNone(read_node.detect(self.request))
            run.return_value = b'{"version":"26.2.1","v8":"16.1.2.3","intl":false}'
            self.assertNotEqual(read_node.detect(self.request)["key"], before["key"])
            pin.unlink()
            self.put("deno.json", "{}")
            self.assertIsNone(read_node.detect(self.request))

    def test_v8_and_commonjs(self):
        base = "deps/v8/src/"
        self.put(base + "init/bootstrapper.cc", '#ifdef V8_INTL_SUPPORT\n"spin", Builtin::kDeskPrototypeSpinIntl\n'
                 '#else\n"spin", Builtin::kDeskPrototypeSpin\n#endif\n"spin", Builtin::kWheelSpin')
        self.put(base + "builtins/impl.cc", "BUILTIN(DeskPrototypeSpinIntl) {}\nBUILTIN(DeskPrototypeSpin) {}")
        self.put(base + "builtins/impl.tq", "transitioning builtin WheelSpin(x: Type): Number { return 0; }")
        self.put("lib/tools.js", "function spin() {}\nfunction hidden() {}\nmodule.exports = {\n  spin,\n};")
        matches = read_node.exports(self.root, True)
        self.assertEqual(matches["Desk.spin"][0], base + "builtins/impl.cc")
        self.assertEqual(matches["Desk.spin"][1], 1)
        self.assertEqual(read_node.exports(self.root, False)["Desk.spin"][1], 2)
        self.assertEqual(matches["Wheel.spin"][4], "Torque")
        self.assertEqual(matches["node:tools.spin"][4], "JavaScript")
        self.assertNotIn("node:tools.hidden", matches)

    def test_archive_boundary(self):
        archive = self.root / "archive"
        with tarfile.open(archive, "w") as tar:
            for path in ["src/code.c", "../escaped", "/absolute", "symlink"]:
                info = tarfile.TarInfo("release/" + path)
                if path == "symlink":
                    info.type, info.linkname = tarfile.SYMTYPE, "../escaped"
                tar.addfile(info, io.BytesIO())
        dest = self.root / "out"
        index.extract(archive, dest, "release/", lambda _: True, 100)
        self.assertEqual(list(dest.rglob("*")), [dest / "src", dest / "src/code.c"])
        self.assertFalse((self.root / "escaped").exists())


if __name__ == "__main__":
    unittest.main()
