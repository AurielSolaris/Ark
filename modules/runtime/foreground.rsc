package foreground;

use "./config/settings.rsc";
use "./core/oci_bundle.rsc";
use "./host/identity.rsc";
use "./core/workload.rsc";
use "./modules/runtime/containers.rsc";
use "./modules/runtime/crun/adapter.rsc";
use "std:io";
use "std:path";

public int run(string directory, workload.Prepared prepared) {
    oci.Bundle bundle = oci.create(path.join(directory, "rootfs"), prepared.process, prepared.annotations);
    try {
        string state = "";
        try {
            state = containers.stateDirectory(identity.caller().uid, true);
        } catch (Error error) {
            io.error("ark: foreground container tracking unavailable: " + error.message);
        }
        if (state == "") {
            return crun.run(config.defaults().runtimeExecutable, bundle);
        }
        return crun.runAt(config.defaults().runtimeExecutable, bundle, state);
    } finally {
        oci.remove(bundle);
    }
}
