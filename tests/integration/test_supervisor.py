import concurrent.futures
import json
import os
from pathlib import Path
import shutil
import signal
import socket
import stat
import subprocess
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[2]
ARK = ROOT / "ark"
NODE = ROOT / "tests/fixtures/node-toolchain/compose.yaml"
IMAGE = next(line.split("image: ", 1)[1].strip() for line in NODE.read_text().splitlines()
             if "image: " in line)


def eventually(read, condition, timeout=15):
    deadline = time.monotonic() + timeout
    while True:
        value = read()
        if condition(value):
            return value
        if time.monotonic() >= deadline:
            raise AssertionError(f"condition not met, last value was {value!r}")
        time.sleep(0.1)


class SupervisorHarness:
    def setUp(self):
        self.directory = Path(self.enterContext(tempfile.TemporaryDirectory(prefix="ark-sup-test-")))
        self.runtime = self.directory / "run"
        self.runtime.mkdir(mode=0o700)
        self.endpoint = self.runtime / "ark.sock"
        self.env = dict(os.environ, XDG_RUNTIME_DIR=str(self.runtime))
        self.env.pop("ARK_SOCKET", None)
        self.env.pop("ARK_CGROUP_PARENT", None)
        self.supervisors = []
        self.addCleanup(self.cleanup_supervisors)

    def call(self, *args, env=None, check=True):
        result = subprocess.run([ARK, *args], env=self.env if env is None else env,
                                capture_output=True, text=True, timeout=75)
        if check:
            self.assertEqual(result.returncode, 0, f"{args}: {result.stderr}")
            return result.stdout.strip()
        return result

    def start(self, env=None):
        log = self.directory / f"supervisor-{len(self.supervisors)}.log"
        with log.open("w") as output:
            process = subprocess.Popen([ARK, "serve"], env=self.env if env is None else env,
                                       stdout=output, stderr=output, start_new_session=True)
        self.supervisors.append(process)
        try:
            eventually(lambda: self.call("ping", check=False),
                       lambda result: result.returncode == 0 or process.poll() is not None)
            self.assertIsNone(process.poll(), log.read_text())
        except AssertionError as error:
            raise AssertionError(f"supervisor did not start: {log.read_text()}") from error
        return process

    def cleanup_supervisors(self):
        for process in self.supervisors:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait(timeout=5)

    def inspect(self, name):
        return json.loads(self.call("inspect", name))

    def exited(self, name):
        return eventually(lambda: self.inspect(name),
                          lambda row: row["status"] == "stopped" and row["exitCode"] is not None)


@unittest.skipUnless(os.environ.get("ARK_TEST_IPC") == "1" or os.environ.get("ARK_TEST_OCI") == "1",
                     "set ARK_TEST_IPC=1 for Unix socket supervisor tests")
class SupervisorControlTest(SupervisorHarness, unittest.TestCase):
    def setUp(self):
        super().setUp()
        self.env["XDG_DATA_HOME"] = str(self.directory / "data")

    def test_socket_permissions_single_owner_and_clean_shutdown(self):
        process = self.start()
        self.assertEqual(self.call("ping"), "pong")
        rejected = subprocess.run(["runescript", "run", "--module-dir", ROOT, ROOT / "cli/control.rsc",
                                   "ping"], env=dict(self.env, ARK_IPC_UID=str(os.geteuid() + 1)),
                                  capture_output=True, text=True, timeout=5)
        self.assertNotEqual(rejected.returncode, 0)
        self.assertIn("peer belongs to a different user", rejected.stderr)
        self.assertEqual(stat.S_IMODE(self.endpoint.stat().st_mode), 0o700)
        store = self.directory / "data/ark/supervisor-v1"
        self.assertEqual(stat.S_IMODE(store.stat().st_mode), 0o700)
        second = self.call("serve", check=False)
        self.assertIn("another supervisor owns this socket", second.stderr)
        second = self.call("serve", "--socket", self.runtime / "second.sock", check=False)
        self.assertIn("another supervisor owns this store", second.stderr)

        with socket.socket(socket.AF_UNIX) as connection:
            connection.settimeout(3)
            connection.connect(str(self.endpoint))
            connection.sendall(b"X" * 9000)
            connection.shutdown(socket.SHUT_WR)
            try:
                self.assertEqual(connection.recv(32), b"")
            except ConnectionResetError:
                pass
        self.assertEqual(self.call("ping"), "pong")
        self.call("supervisor", "shutdown")
        self.assertEqual(process.wait(timeout=5), 0)
        self.assertFalse(self.endpoint.exists())

        self.endpoint.write_text("preserve this regular file")
        refused = self.call("serve", check=False)
        self.assertNotEqual(refused.returncode, 0)
        self.assertEqual(self.endpoint.read_text(), "preserve this regular file")

    def test_transport_rejects_a_peer_with_a_different_uid(self):
        fixture = ROOT / "tests/fixtures/supervisor/peer.rsc"
        # The harness deliberately configures a different expected peer UID
        # so the SO_PEERCRED branch is exercised even on a single-user host.
        with subprocess.Popen(["runescript", "run", "--module-dir", ROOT, fixture, self.endpoint,
                               str(os.geteuid() + 1)], env=self.env, stdout=subprocess.DEVNULL,
                              stderr=subprocess.PIPE) as process:
            try:
                eventually(self.endpoint.exists, bool)
                with socket.socket(socket.AF_UNIX) as connection:
                    connection.settimeout(3)
                    connection.connect(str(self.endpoint))
                    try:
                        connection.sendall(b"ARK/1 PING")
                        connection.shutdown(socket.SHUT_WR)
                        self.assertEqual(connection.recv(32), b"")
                    except (BrokenPipeError, ConnectionResetError):
                        pass
            finally:
                process.terminate()
                _, errors = process.communicate(timeout=5)
                self.assertEqual(errors, b"")

    def test_background_supervisor_takes_over_after_abrupt_exit(self):
        process = self.start()
        process.kill()
        self.assertEqual(process.wait(timeout=5), -signal.SIGKILL)
        self.assertTrue(self.endpoint.is_socket())
        self.call("supervisor", "start")
        try:
            self.assertEqual(self.call("ping"), "pong")
        finally:
            self.call("supervisor", "shutdown")
        eventually(self.endpoint.exists, lambda present: not present)


@unittest.skipUnless(os.environ.get("ARK_TEST_OCI") == "1", "set ARK_TEST_OCI=1 for rootless OCI integration")
class SupervisorRuntimeTest(SupervisorHarness, unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        work = tempfile.TemporaryDirectory(prefix="ark-sup-data-")
        cls.addClassCleanup(work.cleanup)
        cls.shared = Path(work.name)
        runtime = cls.shared / "runtime"
        runtime.mkdir(mode=0o700)
        env = dict(os.environ, XDG_DATA_HOME=str(cls.shared), XDG_RUNTIME_DIR=str(runtime))
        result = subprocess.run([ARK, "compose", "run", NODE], env=env, text=True, capture_output=True, timeout=90)
        if result.returncode != 0:
            raise AssertionError(result.stderr)
        if result.stdout.strip() != "v24.24.0":
            raise AssertionError(result.stdout)

    def setUp(self):
        super().setUp()
        self.data = self.directory / "data"
        self.data.joinpath("ark").mkdir(parents=True, mode=0o700)
        # Share only the verified image cache across cases. Each test has its
        # own persistent metadata, OCI root and control socket.
        self.data.joinpath("ark/images").symlink_to(self.shared / "ark/images", target_is_directory=True)
        self.env["XDG_DATA_HOME"] = str(self.data)
        self.store = self.data / "ark/supervisor-v1"
        self.addCleanup(self.cleanup_workloads)

    def cleanup_workloads(self):
        if not self.store.exists():
            return
        if not any(process.poll() is None for process in self.supervisors):
            self.start()
        for row in json.loads(self.call("ps")):
            if row["status"] in ("running", "paused"):
                self.call("kill", row["id"], check=False)
            self.call("rm", row["id"], check=False)
        self.call("supervisor", "shutdown", check=False)

    def detached(self, name, script):
        return self.call("run", "-d", "--name", name, IMAGE, "node", "-e", script)

    def test_created_start_restart_stop_kill_remove_and_concurrent_actions(self):
        self.start()
        cmd = "process.on('SIGTERM',()=>setTimeout(()=>process.exit(37),2300));setInterval(()=>{},1000)"
        identifier = self.call("create", "--name", "worker", IMAGE, "node", "-e", cmd)
        initial = self.inspect("worker")
        self.assertEqual(initial["status"], "created")
        self.assertIsNone(initial["exitCode"])
        self.assertEqual(stat.S_IMODE((self.store / f"containers/{identifier}.json").stat().st_mode), 0o600)
        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as workers:
            starts = list(workers.map(lambda _: self.call("start", "worker", check=False), range(2)))
        self.assertEqual(sum(result.returncode == 0 for result in starts), 1)
        self.assertEqual(self.inspect("worker")["runtimeId"], initial["runtimeId"])
        eventually(lambda: self.inspect("worker"), lambda row: (row["uptimeMs"] or 0) > 500)
        self.call("restart", identifier)
        restarted = self.inspect("worker")
        self.assertEqual(restarted["status"], "running")
        self.assertNotEqual(restarted["runtimeId"], initial["runtimeId"])
        self.assertNotEqual(self.call("rm", identifier, check=False).returncode, 0)
        eventually(lambda: self.inspect("worker"), lambda row: (row["uptimeMs"] or 0) > 500)
        self.call("stop", "worker")
        stopped = self.exited("worker")
        self.assertEqual((stopped["exitCode"], stopped["exitSignal"]), (37, 0))
        self.assertFalse((self.store / "runtime" / stopped["boot"] / stopped["runtimeId"]).exists())
        self.call("start", "worker")
        self.call("kill", "worker")
        killed = self.exited("worker")
        self.assertEqual((killed["exitCode"], killed["exitSignal"]), (137, 9))
        self.call("rm", identifier)
        self.assertFalse(Path(killed["bundle"]).exists())
        self.assertEqual(json.loads(self.call("ps")), [])
        unstarted = self.call("create", IMAGE, "node", "-v")
        self.call("rm", unstarted)

    def test_runtime_reconciliation_after_sigkill_while_workloads_run_and_exit(self):
        supervisor = self.start()
        timer = "setTimeout(()=>process.exit(63),2500)"
        live = self.detached("survivor", "setInterval(()=>{},1000)")
        finished = self.detached("timer", timer)
        running = self.inspect(live)
        supervisor.kill()
        self.assertEqual(supervisor.wait(timeout=5), -signal.SIGKILL)
        self.assertTrue(Path(f"/proc/{running['pid']}").exists())
        receipt = self.store / "bundles" / finished
        eventually(lambda: list(receipt.glob("*/exit.json")), bool)
        self.assertFalse(any(process.poll() is None for process in self.supervisors))

        # A stale persisted row is never treated as a live runtime process.
        stale = dict(running, id="ark-" + "A" * 26, name="stale", runtimeId="ark-" + "B" * 26)
        (self.store / f"containers/{stale['id']}.json").write_text(json.dumps(stale))
        (self.store / "containers/.tmp-interrupted").write_text('{"incomplete"')
        self.start()
        recovered = self.inspect(live)
        self.assertEqual((recovered["status"], recovered["pid"], recovered["runtimeId"]),
                         ("running", running["pid"], running["runtimeId"]))
        self.assertEqual(self.exited(finished)["exitCode"], 63)
        reconciled = self.inspect("stale")
        self.assertEqual((reconciled["status"], reconciled["pid"], reconciled["exitCode"]),
                         ("stopped", 0, None))
        self.assertFalse((self.store / "containers/.tmp-interrupted").exists())

        self.call("supervisor", "shutdown")
        self.assertEqual(self.supervisors[-1].wait(timeout=5), 0)
        self.assertTrue(Path(f"/proc/{running['pid']}").exists())
        self.start()
        self.call("kill", live)
        self.assertEqual(self.exited(live)["exitSignal"], 9)

    def test_runtime_creation_failure_is_retained_and_retryable(self):
        real = shutil.which("crun")
        bin_dir = self.directory / "bin"
        bin_dir.mkdir()
        runtime = bin_dir / "crun"
        # Affect create only. The retained bundle can be used for a retry.
        runtime.write_text("#!/bin/sh\n"
                           "for arg do\n"
                           '  if [ "$arg" = create ] && [ -f "$ARK_FAIL_CREATE" ]; then exit 66; fi\n'
                           "done\n"
                           f'exec "{real}" "$@"\n')
        runtime.chmod(0o700)
        flag = self.directory / "fail-create"
        flag.touch()
        self.env.update(PATH=str(bin_dir) + ":" + self.env["PATH"], ARK_FAIL_CREATE=str(flag))
        self.start()
        result = self.call("create", "--name", "retry", IMAGE, "node", "-e", "process.exit(23)", check=False)
        self.assertNotEqual(result.returncode, 0)
        failed = self.inspect("retry")
        self.assertEqual(failed["status"], "failed")
        self.assertIsNone(failed["exitCode"])
        flag.unlink()
        self.call("start", "retry")
        self.assertEqual(self.exited("retry")["exitCode"], 23)

    def test_compose_detach_project_filter_start_stop_and_validation(self):
        self.start()
        filename = self.directory / "compose.yaml"
        command = ["node", "-e", "process.on('SIGTERM',()=>process.exit(+process.env.TEST_EXIT));setInterval(()=>{},1000)"]
        filename.write_text(f"name: supervised\nservices:\n  worker:\n    image: {IMAGE}\n"
                            f"    pull_policy: never\n    command: {json.dumps(command)}\n"
                            "    environment: [TEST_EXIT]\n")
        self.env["TEST_EXIT"] = "45"
        identifier = self.call("compose", "run", "-d", filename, "worker")
        row, = json.loads(self.call("compose", "ps", filename, "worker"))
        self.assertEqual((row["id"], row["project"], row["service"]), (identifier, "supervised", "worker"))
        self.assertEqual(json.loads(self.call("ps", "--project", "other")), [])
        self.assertFalse(row["metrics"]["available"])
        eventually(lambda: self.inspect(identifier), lambda row: (row["uptimeMs"] or 0) > 500)
        self.call("compose", "stop", filename, "worker")
        self.assertEqual(self.exited(identifier)["exitCode"], 45)
        self.call("compose", "start", filename)
        self.assertEqual(self.inspect(identifier)["status"], "running")
        filename.write_text(filename.read_text() + '    ports: ["8080:80"]\n')
        failed = self.call("compose", "run", "-d", filename, check=False)
        self.assertNotEqual(failed.returncode, 0)
        self.assertIn('service "worker" uses unsupported field "ports"', failed.stderr)
        self.assertEqual(len(json.loads(self.call("ps", "--project", "supervised"))), 1)

    @unittest.skipUnless(os.environ.get("ARK_TEST_CGROUP_PARENT"),
                         "set ARK_TEST_CGROUP_PARENT to a delegated cgroup path")
    def test_delegated_cgroup_reports_real_telemetry_and_is_cleaned(self):
        self.env["ARK_CGROUP_PARENT"] = os.environ["ARK_TEST_CGROUP_PARENT"]
        self.start()
        identifier = self.detached("metrics", "setInterval(()=>{const end=Date.now()+20;while(Date.now()<end){}},100)")
        row = eventually(lambda: self.inspect(identifier),
                         lambda item: item["metrics"]["available"] and item["metrics"]["cpuPercent"] is not None)
        sample = row["metrics"]
        self.assertGreater(sample["cpu"]["usage_usec"], 0)
        self.assertGreater(sample["cpuPercent"], 0)
        self.assertGreater(sample["memoryBytes"], 0)
        self.assertGreater(sample["processes"], 0)
        self.assertGreaterEqual(sample["tasks"], sample["processes"])
        self.assertGreater(row["uptimeMs"], 0)
        self.assertTrue(row["cpuHistory"])
        self.assertIn(f"0::{row['cgroup']}\n", Path(f"/proc/{row['pid']}/cgroup").read_text())
        path = Path("/sys/fs/cgroup" + row["cgroup"])
        self.assertTrue(path.is_dir())
        self.call("kill", identifier)
        self.exited(identifier)
        eventually(path.exists, lambda exists: not exists)
        self.assertFalse(self.inspect(identifier)["metrics"]["available"])

    @unittest.skipUnless(os.environ.get("ARK_TEST_DESKTOP") == "1",
                         "set ARK_TEST_DESKTOP=1 on a RuneScript OpenGL/X11 session")
    def test_desktop_clients_refresh_start_stop_and_close_independently(self):
        from x11_driver import X11

        self.start()
        identifier = self.call("create", "--name", "desktop-worker", IMAGE,
                               "node", "-e", "process.on('SIGTERM',()=>process.exit(38));setInterval(()=>{},1000)")
        with X11() as display:
            windows = display.windows()
            with subprocess.Popen([ARK, "ui"], env=self.env, stdout=subprocess.DEVNULL,
                                  stderr=subprocess.PIPE) as desktop:
                try:
                    window = next(iter(eventually(lambda: display.windows() - windows, bool, timeout=12)))
                    display.click(window, 870, 353)  # Inspect
                    display.click(window, 170, 490)  # Start
                    running = eventually(lambda: self.inspect(identifier), lambda row: row["status"] == "running")
                    display.close(window)
                    self.assertEqual(desktop.wait(timeout=12), 0)
                finally:
                    if desktop.poll() is None:
                        desktop.terminate()
                    _, errors = desktop.communicate(timeout=5)
                self.assertEqual(errors, b"")

            recovered = self.inspect(identifier)
            self.assertEqual((recovered["status"], recovered["pid"]), ("running", running["pid"]))
            with subprocess.Popen([ARK, "ui"], env=self.env, stdout=subprocess.DEVNULL,
                                  stderr=subprocess.PIPE) as desktop:
                try:
                    window = next(iter(eventually(lambda: display.windows() - windows, bool, timeout=12)))
                    display.click(window, 870, 48)   # Refresh
                    display.click(window, 870, 353)  # Inspect
                    display.click(window, 170, 490)  # Stop
                    self.assertEqual(self.exited(identifier)["exitCode"], 38)
                    display.click(window, 870, 48)   # Refresh terminal state
                    display.click(window, 250, 490)  # Remove
                    eventually(lambda: json.loads(self.call("ps")), lambda rows: rows == [])
                    display.close(window)
                    self.assertEqual(desktop.wait(timeout=12), 0)
                finally:
                    if desktop.poll() is None:
                        desktop.terminate()
                    _, errors = desktop.communicate(timeout=5)
                self.assertEqual(errors, b"")

    def test_recovery_preserves_in_flight_create_worker(self):
        real = shutil.which("crun")
        bin_dir = self.directory / "shim"
        bin_dir.mkdir()
        runtime = bin_dir / "crun"
        runtime.write_text("#!/bin/sh\n"
                           "for arg do\n"
                           '  if [ "$arg" = create ] && [ ! -e "$ARK_CREATE_RELEASE" ]; then\n'
                           '    touch "$ARK_CREATE_ENTERED"\n'
                           '    while [ ! -e "$ARK_CREATE_RELEASE" ]; do sleep 0.1; done\n'
                           "  fi\n"
                           "done\n"
                           f'exec "{real}" "$@"\n')
        runtime.chmod(0o700)
        entered = self.directory / "entered"
        release = self.directory / "release"
        self.env.update(PATH=str(bin_dir) + ":" + self.env["PATH"],
                        ARK_CREATE_ENTERED=str(entered), ARK_CREATE_RELEASE=str(release))
        supervisor = self.start()
        try:
            with subprocess.Popen([ARK, "create", "--name", "recover-create", IMAGE, "node", "-v"],
                                  env=self.env, stdout=subprocess.PIPE, stderr=subprocess.PIPE) as caller:
                eventually(entered.exists, bool)
                supervisor.kill()
                self.assertEqual(supervisor.wait(timeout=5), -signal.SIGKILL)
                caller.communicate(timeout=10)
                self.assertNotEqual(caller.returncode, 0)
            self.start()
            pending = self.inspect("recover-create")
            self.assertEqual(pending["status"], "creating")
            self.assertEqual(pending["pid"], 0)
        finally:
            release.touch()
        created = eventually(lambda: self.inspect("recover-create"), lambda row: row["status"] == "created")
        self.assertEqual(created["runtimeId"], pending["runtimeId"])
        self.call("start", "recover-create")
        self.assertEqual(self.exited("recover-create")["exitCode"], 0)
