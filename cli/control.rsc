package main;

use "./cli/control_options.rsc";
use "./ipc/client.rsc";
use "./supervisor/control.rsc";
use "rune:unix";
use "std:io";
use "std:json";
use "std:process";
use "std:time";

private void launch(string endpoint, uint32 uid) {
    try {
        client.ping(endpoint, uid);
        return;
    } catch (Error error) {
        if (!client.offline(error)) {
            throw error;
        }
    }
    Array<string> overrides = [];
    unix.Child child = unix.spawn(process.env("ARK_LAUNCHER"), ["serve", "--socket", endpoint],
        "", overrides, true, "null", "null", "null", true);
    try {
        int64 deadline = time.nowMilliSec() + 4000;
        while (time.nowMilliSec() < deadline) {
            try {
                client.ping(endpoint, uid);
                return;
            } catch (Error error) {
                if (!client.offline(error)) {
                    throw error;
                }
            }
            if (unix.exitKind(unix.wait(child, 0)) == "launch-failed") {
                break;
            }
            time.sleep(50);
        }
        throw new Error("supervisor did not start; run ark serve in the foreground for diagnostics");
    } finally {
        unix.close(child);
    }
}

protected int main() {
    Array<string> original = process.args();
    Array<string> args = original;
    string usage = "Usage: ark (serve | ping | supervisor start | supervisor shutdown) [--socket PATH]";
    if (original.length == 0) {
        io.error(usage);
        return 2;
    }
    if (original[0] == "supervisor") {
        args = original.slice(1, original.length);
    }
    if (args.length == 1 && (args[0] == "--help" || args[0] == "-h") ||
        args.length == 2 && (args[1] == "--help" || args[1] == "-h")) {
        trace(usage);
        return 0;
    }
    try {
        string endpoint = controlOptions.socketPath(args);
        uint32 uid = controlOptions.peerUid();
        if (original[0] == "serve") {
            supervisor.serve(endpoint, uid);
        } else if (original[0] == "ping") {
            client.ping(endpoint, uid);
            trace("pong");
        } else if (args[0] == "start") {
            launch(endpoint, uid);
            trace(endpoint);
        } else if (args[0] == "shutdown") {
            trace(json.asString(client.call(endpoint, uid, "shutdown", "", "")));
        } else {
            throw new ArgumentError(usage);
        }
        return 0;
    } catch (ArgumentError error) {
        io.error(error.message);
        return 2;
    } catch (Error error) {
        io.error("ark " + original[0] + ": " + error.message);
        return 1;
    }
}
