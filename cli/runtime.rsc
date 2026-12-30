package main;

use "./config/settings.rsc";
use "./core/oci_bundle.rsc";
use "./modules/runtime/crun/adapter.rsc";
use "std:io";
use "std:process";
use "std:string";

protected int main() {
    Array<string> args = process.args();
    string usage = "Usage: ark runtime smoke [--config FILE] ROOTFS COMMAND [ARG...]";
    if (args.length == 2 && (args[1] == "--help" || args[1] == "-h")) {
        trace(usage);
        return 0;
    }
    if (args.length < 4 || args[1] != "smoke") {
        io.error(usage);
        return 2;
    }

    int rootIndex = 2;
    if (args[2] == "--config") {
        if (args.length < 6) {
            io.error(usage);
            return 2;
        }
        rootIndex = 4;
    }
    try {
        config.Settings settings = config.defaults();
        if (rootIndex == 4) {
            settings = config.loadSettings(args[3]);
        }
        Array<string> argv = args.slice(rootIndex + 1, args.length);
        if (!string.hasPrefix(argv[0], "/") || argv[0] == "/") {
            throw new ArgumentError("the fixture command must be an absolute path inside the root filesystem");
        }
        oci.Process workload = oci.Process{args: argv, env: ["PATH=/usr/bin:/bin"], cwd: "/"};
        oci.Bundle bundle = oci.create(args[rootIndex], workload, oci.Annotations{project: "", service: "", image: "", digest: ""});
        try {
            return crun.run(settings.runtimeExecutable, bundle);
        } finally {
            oci.remove(bundle);
        }
    } catch (Error error) {
        io.error("ark runtime smoke: " + error.message);
        return 125;
    }
}
