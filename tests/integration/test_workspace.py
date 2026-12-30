import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]


@unittest.skipUnless(shutil.which("runescript"), "requires the RuneScript VM")
class WorkspaceCleanupTest(unittest.TestCase):
    def test_cleanup_handles_readonly_oci_directories_without_following_links(self):
        with tempfile.TemporaryDirectory(prefix="ark-workspace-test-") as home:
            base = Path(home)
            workspace = base / "workspace"
            layer_directory = workspace / "read-only"
            layer_directory.mkdir(parents=True)
            (layer_directory / "file").write_text("layer payload")
            protected = base / "protected"
            protected.mkdir(mode=0o500)
            (layer_directory / "outside").symlink_to(protected)
            layer_directory.chmod(0o500)
            program = base / "cleanup.rsc"
            program.write_text(
                'package main;\n'
                'use "./core/workspace.rsc";\n'
                'use "std:process";\n'
                'protected int main() { workspace.remove(process.args()[0]); return 0; }\n'
            )
            try:
                result = subprocess.run(
                    ["runescript", "run", "--module-dir", ROOT, program, workspace],
                    capture_output=True, text=True, timeout=5, env=os.environ,
                )
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertFalse(workspace.exists())
                self.assertEqual(protected.stat().st_mode & 0o777, 0o500)
            finally:
                if layer_directory.exists():
                    layer_directory.chmod(0o700)
                protected.chmod(0o700)
