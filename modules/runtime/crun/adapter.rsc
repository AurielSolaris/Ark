package crun;

use "./core/oci_bundle.rsc";
use "rune:unix";
use "std:path";

public int run(string executable, oci.Bundle bundle) {
    Array<string> argv = ["--root", path.join(bundle.directory, "state"),
        "--cgroup-manager", "disabled", "--rootless=true", "run", "--bundle", bundle.directory, bundle.id];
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
