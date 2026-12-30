package main;

use "./ipc/protocol.rsc";
use "./ipc/unix_transport.rsc";
use "std:process";

private string handle(string message) {
    if (message == protocol.ping()) {
        return protocol.pong();
    }
    return protocol.unsupportedRequest();
}

private bool tick() {
    return true;
}

protected int main() {
    Array<string> args = process.args();
    unixTransport.serve(args[0], (uint32)args[1], handle, tick);
    return 0;
}
