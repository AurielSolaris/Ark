package controlOptions;

use "std:process";
use "std:string";

public string socketPath(Array<string> args) {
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

public uint32 peerUid() {
    if (!process.hasEnv("ARK_IPC_UID")) {
        throw new Error("launch this command through ark");
    }
    return (uint32) process.env("ARK_IPC_UID");
}
