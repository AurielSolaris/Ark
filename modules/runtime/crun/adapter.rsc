package crun;

use "./core/oci_bundle.rsc";
use "./host/child_output.rsc";
use "rune:unix";
use "std:path";
use "std:process";

private Array<string> baseArgs(string state) {
    return ["--root", state, "--cgroup-manager", "disabled", "--rootless=true"];
}

public string listJSON(string executable, string state) {
    Array<string> argv = baseArgs(state);
    argv.push("list");
    argv.push("--format=json");
    return childOutput.capture(executable, argv, 3000, "crun list");
}

public string stateJSON(string executable, string state, string id) {
    Array<string> argv = baseArgs(state);
    argv.push("state");
    argv.push(id);
    return childOutput.capture(executable, argv, 3000, "crun state");
}

public string terminate(string executable, string state, string id) {
    Array<string> argv = baseArgs(state);
    argv.push("kill");
    argv.push(id);
    argv.push("TERM");
    return childOutput.capture(executable, argv, 3000, "crun kill");
}

public int run(string executable, oci.Bundle bundle) {
    return runAt(executable, bundle, path.join(bundle.directory, "state"));
}

public int runAt(string executable, oci.Bundle bundle, string state) {
    Array<string> argv = baseArgs(state);
    argv.push("run");
    argv.push("--bundle");
    argv.push(bundle.directory);
    argv.push(bundle.id);
    Array<string> overrides = [];
    unix.Child child = unix.spawn(executable, argv, "", overrides, true, "null", "inherit", "inherit", false);
    try {
        unix.Exit result = unix.wait(child, -1);
        string kind = unix.exitKind(result);
        if (kind == "exited") {
            return unix.exitCode(result);
        }
        if (kind == "signaled") {
            return 128 + unix.exitCode(result);
        }
        throw new Error(executable + ": " + unix.exitMessage(result));
    } finally {
        unix.close(child);
    }
}

private Array<string> managedArgs(string state, string cgroup) {
    if (cgroup != "") {
        return ["--root", state, "--cgroup-manager", "cgroupfs", "--rootless=true"];
    }
    return baseArgs(state);
}

public string managedList(string executable, string state) {
    return listJSON(executable, state);
}

public void lifecycle(string executable, string state, string cgroup, string attempt, string operation, string id, string signal) {
    Array<string> args = ["__oci-command", executable];
    for each (string argument in managedArgs(state, cgroup)) {
        args.push(argument);
    }
    args.push(operation);
    args.push(id);
    if (signal != "") {
        args.push(signal);
    }
    childOutput.detachedRun(process.env("ARK_LAUNCHER"), args, attempt, 8000, "crun " + operation);
}

public void launchMonitor(string executable, string state, string cgroup, oci.Bundle bundle, string attempt) {
    Array<string> args = ["__exit-monitor", executable];
    for each (string argument in managedArgs(state, cgroup)) {
        args.push(argument);
    }
    args.push("--log");
    args.push(path.join(attempt, "runtime-error"));
    args.push("create");
    args.push("--bundle");
    args.push(bundle.directory);
    args.push("--pid-file");
    args.push(path.join(attempt, "init.pid"));
    args.push(bundle.id);
    Array<string> overrides = [];
    unix.Child monitor = unix.spawn(process.env("ARK_LAUNCHER"), args, attempt, overrides, true,
        "null", "null", "null", true);
    try {
        unix.Exit result = unix.wait(monitor, 0);
        if (unix.exitKind(result) == "launch-failed") {
            throw new Error("could not start the OCI exit monitor: " + unix.exitMessage(result));
        }
    } finally {
        unix.close(monitor);
    }
}
