package main;

use "./ipc/protocol.rsc";
use "./ipc/unix_transport.rsc";
use "./supervisor/control.rsc";
use "std:io";
use "std:process";
use "std:string";

private string socketPath(Array<string> args) {
    string endpoint = "";
    if (args.length == 3 && args[1] == "--socket") {
        endpoint = args[2];
    } else if (args.length == 1) {
        string runtimeDir = process.env("XDG_RUNTIME_DIR");
        if (runtimeDir == "") {
            throw new ArgumentError("set XDG_RUNTIME_DIR or pass --socket PATH");
        }
        endpoint = runtimeDir + "/ark.sock";
    } else {
        throw new ArgumentError("expected at most one --socket PATH option");
    }
    if (!string.hasPrefix(endpoint, "/") || string.hasSuffix(endpoint, "/")) {
        throw new ArgumentError("socket path must be an absolute file path");
    }
    return endpoint;
}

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
        endpoint = socketPath(args);
    } catch (ArgumentError error) {
        io.error("ark " + command + ": " + error.message);
        io.error(usage);
        return 2;
    }

    try {
        if (!process.hasEnv("ARK_IPC_UID")) {
            throw new Error("launch this command through ark");
        }
        uint32 uid = (uint32) process.env("ARK_IPC_UID");
        if (command == "serve") {
            unixTransport.serve(endpoint, uid, supervisor.handleRequest);
        } else {
            string reply = unixTransport.request(endpoint, uid, protocol.ping());
            if (reply != protocol.pong()) {
                throw new Error("unexpected control response");
            }
            trace("pong");
        }
        return 0;
    } catch (Error error) {
        io.error("ark " + command + ": " + error.message);
        return 1;
    }
}
