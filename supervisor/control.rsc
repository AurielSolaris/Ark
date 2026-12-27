package supervisor;

use "./ipc/protocol.rsc";

public string handleRequest(string message) {
    if (message == protocol.ping()) {
        return protocol.pong();
    }
    return protocol.unsupportedRequest();
}
