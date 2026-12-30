package main;

use "./modules/compose/client.rsc";
use "./config/settings.rsc";
use "./core/oci_bundle.rsc";
use "./core/workspace.rsc";
use "./host/identity.rsc";
use "./modules/runtime/containers.rsc";
use "./modules/runtime/crun/adapter.rsc";
use "std:io";
use "std:path";
use "std:process";

private string trackedState() {
    try {
        return containers.stateDirectory(identity.caller().uid, true);
    } catch (Error error) {
        io.error("ark compose run: container tracking unavailable: " + error.message);
        return "";
    }
}

private int runService(string filename, string service) {
    string directory = workspace.create();
    try {
        compose.Prepared workload = compose.prepare(filename, service, directory);
        oci.Bundle bundle = oci.create(path.join(directory, "rootfs"), workload.process, workload.annotations);
        try {
            string state = trackedState();
            if (state == "") {
                return crun.run(config.defaults().runtimeExecutable, bundle);
            }
            return crun.runAt(config.defaults().runtimeExecutable, bundle, state);
        } finally {
            oci.remove(bundle);
        }
    } finally {
        workspace.remove(directory);
    }
}

protected int main() {
    Array<string> args = process.args();
    string usage = "Usage: ark compose inspect FILE | ark compose run [FILE [SERVICE]]";
    if (args.length == 2 && (args[1] == "--help" || args[1] == "-h")) {
        trace(usage);
        return 0;
    }
    if (args.length >= 2 && args.length <= 4 && args[1] == "run") {
        string filename = "compose.yaml";
        string service = "";
        if (args.length >= 3) {
            filename = args[2];
        }
        if (args.length == 4) {
            service = args[3];
        }
        if (filename == "--help" && args.length == 3) {
            trace(usage);
            return 0;
        }
        if (filename == "" || (args.length == 4 && service == "")) {
            io.error(usage);
            return 2;
        }
        try {
            return runService(filename, service);
        } catch (Error error) {
            io.error("ark compose run: " + error.message);
            return 125;
        }
    }
    if (args.length != 3 || args[1] != "inspect" || args[2] == "") {
        io.error(usage);
        return 2;
    }
    try {
        io.print(compose.inspectJSON(args[2]));
        return 0;
    } catch (Error error) {
        io.error("ark compose inspect: " + error.message);
        return 1;
    }
}
