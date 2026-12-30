package main;

use "./host/identity.rsc";
use "./modules/runtime/containers.rsc";
use "std:io";
use "std:process";

protected int main() {
    Array<string> args = process.args();
    string usage = "Usage: ark ps | ark container ls | ark container inspect ID | ark container stop ID";
    if (args.length == 2 && (args[1] == "--help" || args[1] == "-h")) {
        trace(usage);
        return 0;
    }
    try {
        uint32 uid = identity.caller().uid;
        if ((args.length == 1 && args[0] == "ps") ||
            (args.length == 2 && args[0] == "container" && (args[1] == "ls" || args[1] == "list"))) {
            trace(containers.listJSON(uid));
            return 0;
        }
        if (args.length == 3 && args[0] == "container" && args[1] == "inspect") {
            io.print(containers.inspectJSON(uid, args[2]));
            return 0;
        }
        if (args.length == 3 && args[0] == "container" && args[1] == "stop") {
            containers.stop(uid, args[2]);
            trace(args[2]);
            return 0;
        }
    } catch (Error error) {
        io.error("ark container: " + error.message);
        return 1;
    }
    io.error(usage);
    return 2;
}
