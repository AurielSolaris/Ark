import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
ARK = ROOT / "ark"


class LauncherTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory(prefix="ark-launcher-")
        self.addCleanup(work.cleanup)
        self.directory = Path(work.name)
        self.env = dict(os.environ, PATH=str(self.directory))

    def invoke(self, *args, launcher=ARK):
        return subprocess.run(
            [launcher, *args], cwd=self.directory, env=self.env,
            capture_output=True, text=True, timeout=5,
        )

    def write_vm_fixture(self):
        vm = self.directory / "runescript"
        vm.write_text(
            f"#!{sys.executable}\n"
            "import json, os, sys\n"
            "mask = os.umask(0)\n"
            "print(json.dumps([sys.argv[1:], os.environ.get('ARK_IPC_UID'), mask, "
            "os.environ.get('ARK_COMPOSE_HELPER'), os.environ.get('ARK_RUN_UID'), "
            "os.environ.get('ARK_RUN_GID')]))\n"
            "sys.exit(29)\n"
        )
        vm.chmod(0o700)

    def test_help_and_version_execute_without_the_vm(self):
        with ARK.open("rb") as executable:
            header = executable.read(20)
        self.assertEqual(header[:5], b"\x7fELF\x02")
        self.assertEqual(header[18:20], b"\x3e\x00")
        for flag in ("--help", "--version"):
            with self.subTest(flag=flag):
                result = self.invoke(flag)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn("ark", result.stdout)

    def test_routes_and_passes_literal_arguments_from_a_symlink(self):
        self.write_vm_fixture()
        link = self.directory / "ark-link"
        link.symlink_to(ARK)
        self.env["ARK_IPC_UID"] = "unexpected"
        for entry, args in (
            ("main.rsc", ["config", "check", "file with spaces.json"]),
            ("control.rsc", ["serve", "--socket", "/tmp/a $b.sock"]),
            ("control.rsc", ["ping", "--socket", ""]),
            ("ui.rsc", ["ui", "--socket", "/tmp/a'b.sock"]),
            ("ui.rsc", ["ui", "--compose", "tool chain.yaml"]),
            ("compose.rsc", ["compose", "inspect", "tool chain.yaml"]),
            ("compose.rsc", ["compose", "run", "tool chain.yaml"]),
            ("image.rsc", ["image", "ls"]),
            ("image.rsc", ["image", "inspect", "node:24-alpine"]),
            ("container.rsc", ["ps"]),
            ("container.rsc", ["container", "inspect", "ark-TEST"]),
            ("runtime.rsc", ["runtime", "smoke", "/tmp/root fs", "/probe", "a b"]),
        ):
            with self.subTest(command=args[0]):
                result = self.invoke(*args, launcher=link)
                self.assertEqual(result.returncode, 29, result.stderr)
                forwarded, uid, mask, helper, run_uid, run_gid = json.loads(result.stdout)
                self.assertEqual(forwarded, ["run", "--module-dir", str(ROOT),
                                             str(ROOT / "cli" / entry), *args])
                if entry in ("control.rsc", "ui.rsc"):
                    self.assertEqual((uid, mask), (str(os.geteuid()), 0o077))
                if entry in ("compose.rsc", "ui.rsc", "image.rsc"):
                    self.assertEqual(helper, str(ROOT / "ark-compose"))
                if entry in ("compose.rsc", "runtime.rsc", "container.rsc"):
                    self.assertEqual((run_uid, run_gid), (str(os.geteuid()), str(os.getegid())))

    def test_missing_vm_reports_an_exec_error(self):
        result = self.invoke("config", "check", "fixture.json")
        self.assertEqual(result.returncode, 127, result.stderr)
        self.assertIn("launch runescript", result.stderr)
