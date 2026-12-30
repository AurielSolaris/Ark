package client;

use "./ipc/protocol.rsc";
use "./ipc/unix_transport.rsc";
use "std:json";
use "std:string";

public void ping(string endpoint, uint32 uid) {
    if (unixTransport.request(endpoint, uid, protocol.ping(), 2000) != protocol.pong()) {
        throw new Error("unexpected control response");
    }
}

public json.Value call(string endpoint, uint32 uid, string action, string target, string name) {
    int64 timeout = 5000;
    if (action == "run" || action == "create" || action == "start" || action == "restart") {
        timeout = 30000;
    }
    return protocol.result(unixTransport.request(endpoint, uid, protocol.encodeRequest(action, target, name), timeout));
}

public bool offline(Error error) {
    return string.hasSuffix(error.message, "connect: no such file or directory") ||
        string.hasSuffix(error.message, "connect: connection refused");
}

public bool notManaged(Error error) {
    return string.hasPrefix(error.message, "managed container ") && string.hasSuffix(error.message, " does not exist");
}
