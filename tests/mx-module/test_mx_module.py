#!/usr/bin/env python3
"""mx-module against a fake ForgeBox: install, nested dependencies, launchers, list, outdated, update, remove.

Usage: MX_MODULE_BIN=build/mx-module python3 tests/mx-module/test_mx_module.py
"""
import os
import pathlib
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
MX = os.path.abspath(os.environ.get("MX_MODULE_BIN", str(ROOT / "build" / "mx-module")))


WINDOWS = sys.platform == "win32"


class MxModuleTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sandbox = pathlib.Path(tempfile.mkdtemp(prefix="mx-module-test-"))
        port_file = cls.sandbox / "port"
        cls.server = subprocess.Popen([sys.executable, str(ROOT / "tests/mx-module/fake_forgebox.py"), str(port_file)])
        # A loaded CI runner can take several seconds to start Python, so wait for the port generously and say what went wrong.
        for _ in range(300):
            if port_file.exists() and port_file.read_text():
                break
            if cls.server.poll() is not None:
                raise RuntimeError("the fake ForgeBox server exited with status %s before it listened" % cls.server.returncode)
            time.sleep(0.1)
        else:
            cls.server.terminate()
            raise RuntimeError("the fake ForgeBox server did not write its port within 30 seconds")
        cls.api = "http://127.0.0.1:%s/api/v1" % port_file.read_text()

    @classmethod
    def tearDownClass(cls):
        cls.server.terminate()
        cls.server.wait()
        subprocess.run(["rm", "-rf", str(cls.sandbox)], check=False)

    def setUp(self):
        self.home = self.sandbox / ("home-%s" % self.id().split(".")[-1])
        self.work = self.sandbox / ("work-%s" % self.id().split(".")[-1])
        self.work.mkdir()
        self.env = dict(os.environ, MATCHBOX_HOME=str(self.home), MX_FORGEBOX_API=self.api, NO_COLOR="1")

    def mx(self, *arguments, cwd=None, env=None):
        return subprocess.run([MX, *arguments], cwd=cwd or self.work, env=env or self.env, capture_output=True, text=True, encoding="utf-8", errors="replace")

    def test_install_nested_dependency_and_launchers(self):
        result = self.mx("install", "tool-app@1.0.0")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(list(self.work.iterdir()), [], "the install left files in the working folder")
        modules = self.home / "modules"
        self.assertTrue((modules / "tool-app" / "ModuleConfig.bx").is_file())
        self.assertTrue((modules / "tool-app" / "modules" / "helper-lib" / "box.json").is_file())
        self.assertIn('"tool-app":"1.0.0"', (modules / "box.json").read_text().replace(" ", ""))
        launcher = self.home / "bin" / ("toolapp.cmd" if WINDOWS else "toolapp")
        self.assertTrue(launcher.is_file())
        self.assertEqual((self.home / "bin" / "extra-tool").read_text().strip(), "#!/bin/sh\necho extra")
        if WINDOWS:
            self.assertIn("module:toolapp", launcher.read_text())
            return
        self.assertTrue(os.access(launcher, os.X_OK))
        # The launcher runs the module through matchbox, with MATCHBOX_BINARY overriding the binary.
        stub = self.sandbox / "matchbox-stub"
        stub.write_text('#!/bin/sh\necho "stub $@"\n')
        stub.chmod(0o755)
        ran = subprocess.run([str(launcher), "a", "b"], env=dict(self.env, MATCHBOX_BINARY=str(stub)), capture_output=True, text=True, encoding="utf-8", errors="replace")
        self.assertEqual(ran.stdout.strip(), "stub module:toolapp a b")

    def test_list_outdated_update_and_remove(self):
        self.assertEqual(self.mx("install", "tool-app@1.0.0").returncode, 0)
        listing = self.mx("list").stdout
        self.assertIn("tool-app (1.0.0)", listing)
        self.assertIn("helper-lib (2.0.0)", listing)
        self.assertIn("tool-app: 1.0.0 -> 1.1.0", self.mx("outdated").stdout)
        updated = self.mx("update")
        self.assertEqual(updated.returncode, 0, updated.stdout + updated.stderr)
        self.assertIn("tool-app (1.1.0)", self.mx("list").stdout, updated.stdout + updated.stderr)
        # 1.1.0 no longer declares extra-tool: the update removed the old launcher.
        self.assertFalse((self.home / "bin" / "extra-tool").exists())
        self.assertTrue((self.home / "bin" / ("toolapp.cmd" if WINDOWS else "toolapp")).exists())
        removed = self.mx("remove", "tool-app", "--force")
        self.assertEqual(removed.returncode, 0, removed.stdout)
        self.assertFalse((self.home / "modules" / "tool-app").exists())
        self.assertFalse((self.home / "bin" / ("toolapp.cmd" if WINDOWS else "toolapp")).exists())
        self.assertIn("No modules installed", self.mx("list").stdout)

    def test_local_install_stays_in_the_project(self):
        self.assertEqual(self.mx("install", "helper-lib", "--local").returncode, 0)
        self.assertTrue((self.work / "boxlang_modules" / "helper-lib" / "box.json").is_file())
        # The MatchBox runtime creates its home on start, but nothing is installed there.
        self.assertFalse((self.home / "modules" / "helper-lib").exists())

    def test_unknown_module_and_command_fail(self):
        missing = self.mx("install", "no-such-module")
        self.assertEqual(missing.returncode, 1)
        self.assertIn("not found in ForgeBox", missing.stdout)
        self.assertEqual(self.mx("frobnicate").returncode, 1)

    def test_remove_without_force_needs_a_terminal(self):
        self.assertEqual(self.mx("install", "helper-lib").returncode, 0)
        refused = self.mx("remove", "helper-lib")
        self.assertEqual(refused.returncode, 1)
        self.assertTrue((self.home / "modules" / "helper-lib").exists())


if __name__ == "__main__":
    unittest.main()
