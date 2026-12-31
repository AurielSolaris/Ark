package main;

use "./cli/control_options.rsc";
use "./ui/desktop_app.rsc";
use "std:io";
use "std:process";

protected int main() {
    Array<string> args = process.args();
    string usage = "Usage: ark ui [--socket PATH | --compose FILE]";
    if (args.length == 2 && (args[1] == "--help" || args[1] == "-h")) {
        trace(usage);
        return 0;
    }
    string endpoint = "";
    string filename = "";
    try {
        if (args.length == 3 && args[1] == "--compose" && args[2] != "") {
            filename = args[2];
        } else if (args.length != 1) {
            endpoint = controlOptions.socketPath(args);
        }
        if (endpoint == "") {
            try {
                endpoint = controlOptions.defaultSocket();
            } catch (ArgumentError error) {
                // Local image browsing and YAML inspection can run offline.
            }
        }
        desktopApp.open(endpoint, controlOptions.peerUid(), filename);
        return 0;
    } catch (ArgumentError error) {
        io.error("ark ui: " + error.message);
        io.error(usage);
        return 2;
    } catch (Error error) {
        io.error("ark ui: " + error.message);
        return 1;
    }
}
