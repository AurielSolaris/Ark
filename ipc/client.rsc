package client;

use "./ipc/protocol.rsc";
use "./ipc/unix_transport.rsc";

public void ping(string endpoint, uint32 uid) {
    if (unixTransport.request(endpoint, uid, protocol.ping()) != protocol.pong()) {
        throw new Error("unexpected control response");
    }
}
