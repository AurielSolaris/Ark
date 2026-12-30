package crun;

use "./core/oci_bundle.rsc";
use "./host/child_output.rsc";
use "rune:unix";
use "std:path";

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
