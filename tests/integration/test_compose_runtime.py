import json
import os
import select
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "tests/fixtures/node-toolchain/compose.yaml"
PIN = next(line.split("image: ", 1)[1].strip() for line in FIXTURE.read_text().splitlines()
           if "image: " in line)


@unittest.skipUnless(os.environ.get("ARK_TEST_OCI") == "1", "set ARK_TEST_OCI=1 for rootless OCI integration")
class ComposeRuntimeTest(unittest.TestCase):
    def setUp(self):
        for command in ("runescript", "crun"):
            self.assertIsNotNone(shutil.which(command), f"missing {command}")
        work = tempfile.TemporaryDirectory(prefix="ark-compose-test-")
        self.addCleanup(work.cleanup)
        self.directory = Path(work.name)
        self.runtime = self.directory / "runtime"
        self.runtime.mkdir(mode=0o700)
        self.staging = self.directory / "staging"
        self.staging.mkdir()
        self.env = dict(os.environ, XDG_RUNTIME_DIR=str(self.runtime), TMPDIR=str(self.staging),
                        XDG_DATA_HOME=str(self.directory / "data"), ARK_TEST_ENV="inherited")
        self.env.pop("NODE_VERSION", None)
        self.env.pop("COMPOSE_PROJECT_NAME", None)

    def ark(self, *args, env=None):
        result = subprocess.run(
            [ROOT / "ark", *args], cwd=ROOT, env=self.env if env is None else env,
            capture_output=True, text=True, timeout=60,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout

    def test_pinned_image_lifecycle_and_live_container_state(self):
        self.assertEqual(self.ark("compose", "run", FIXTURE).strip(), "v24.24.0")
        entries = json.loads(self.ark("image", "ls"))
        self.assertEqual(len(entries), 1)
        details = json.loads(self.ark("image", "inspect", PIN))
        self.assertEqual(details["digest"], entries[0]["digest"])
        self.assertGreater(len(details["layers"]), 0)

        offline = dict(self.env, HTTPS_PROXY="http://127.0.0.1:9",
                       https_proxy="http://127.0.0.1:9", NO_PROXY="", no_proxy="")
        file = self.directory / "compose.yaml"
        command = (
            "console.log(JSON.stringify([process.env.ARK_TEST_ENV,process.env.NODE_VERSION ?? null]));"
            "setTimeout(() => process.exit(23), 9000);"
        )
        file.write_text(
            f'name: ark-integration\nservices:\n  node:\n    image: {PIN}\n'
            f'    command: {json.dumps(["node", "-e", command])}\n'
            '    pull_policy: never\n    environment: {ARK_TEST_ENV: null, NODE_VERSION: null}\n'
        )
        with subprocess.Popen([ROOT / "ark", "compose", "run", file], cwd=ROOT, env=offline,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as process:
            try:
                deadline = time.monotonic() + 15
                entries = []
                while time.monotonic() < deadline and process.poll() is None:
                    entries = json.loads(self.ark("ps", env=offline))
                    if entries and entries[0]["status"] == "running":
                        break
                    time.sleep(0.1)
                self.assertTrue(entries, "no tracked foreground container")
                self.assertEqual(entries[0]["service"], "node")
                self.assertEqual(entries[0]["image"], PIN)
                self.assertGreater(entries[0]["pid"], 0)
                state = json.loads(self.ark("container", "inspect", entries[0]["id"], env=offline))
                self.assertEqual(state["status"], "running")
                output, error = process.communicate(timeout=20)
                self.assertEqual(process.returncode, 23, error)
                self.assertEqual(json.loads(output), ["inherited", None])
            finally:
                if process.poll() is None:
                    process.terminate()
                    process.communicate(timeout=20)

        command = "process.on('SIGTERM', () => process.exit(37)); console.log('ready'); setInterval(() => {}, 1000);"
        file.write_text(
            f'name: ark-stop-integration\nservices:\n  node:\n    image: {PIN}\n'
            f'    command: {json.dumps(["node", "-e", command])}\n'
        )
        with subprocess.Popen([ROOT / "ark", "compose", "run", file], cwd=ROOT, env=offline,
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as process:
            try:
                ready, _, _ = select.select([process.stdout], [], [], 15)
                self.assertTrue(ready, "container did not reach its signal handler")
                self.assertEqual(process.stdout.readline().strip(), "ready")
                entries = json.loads(self.ark("ps", env=offline))
                self.assertEqual(len(entries), 1)
                self.assertEqual(self.ark("container", "stop", entries[0]["id"], env=offline).strip(),
                                 entries[0]["id"])
                _, error = process.communicate(timeout=20)
                self.assertEqual(process.returncode, 37, error)
            finally:
                if process.poll() is None:
                    process.terminate()
                    process.communicate(timeout=20)

        self.assertEqual(json.loads(self.ark("ps")), [])
        self.assertEqual(list(self.staging.iterdir()), [])
        self.ark("image", "rm", PIN)
        pruned = json.loads(self.ark("image", "prune"))
        self.assertGreater(pruned["blobs"], 0)
        self.assertGreater(pruned["bytes"], 0)
        self.assertEqual(json.loads(self.ark("image", "ls")), [])
        self.assertEqual(json.loads(self.ark("image", "prune")), {"blobs": 0, "bytes": 0})
