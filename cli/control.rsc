package main;

use "./cli/control_options.rsc";
use "./ipc/client.rsc";
use "./ipc/unix_transport.rsc";
use "./supervisor/control.rsc";
use "std:io";
use "std:process";

protected int main() {
    Array<string> args = process.args();
    if (args.length == 0 || (args[0] != "serve" && args[0] != "ping")) {
        io.error("Usage: ark (serve | ping) [--socket PATH]");
        return 2;
    }
    string command = args[0];
    string usage = "Usage: ark " + command + " [--socket PATH]";
    if (args.length == 2 && (args[1] == "--help" || args[1] == "-h")) {
        trace(usage);
        return 0;
    }

    string endpoint = "";
    try {
        endpoint = controlOptions.socketPath(args);
    } catch (ArgumentError error) {
        io.error("ark " + command + ": " + error.message);
        io.error(usage);
        return 2;
    }

    try {
        uint32 uid = controlOptions.peerUid();
        if (command == "serve") {
            unixTransport.serve(endpoint, uid, supervisor.handleRequest);
        } else {
            client.ping(endpoint, uid);
            trace("pong");
        }
        return 0;
    } catch (Error error) {
        io.error("ark " + command + ": " + error.message);
        return 1;
    }
}
