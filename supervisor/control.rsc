package supervisor;

use "./host/private_paths.rsc";
use "./ipc/protocol.rsc";
use "./ipc/unix_transport.rsc";
use "./supervisor/lifecycle.rsc";
use "./supervisor/store.rsc";
use "rune:unix";
use "std:fs";
use "std:io";
use "std:json";
use "std:path";
use "std:socket";
use "std:string";

private class Server {
    private lifecycle.Manager manager;
    private bool closing = false;

    public Server(lifecycle.Manager manager) {
        this.manager = manager;
    }

    public bool tick() {
        if (this.closing) {
            return false;
        }
        try {
            this.manager.poll();
        } catch (Error error) {
            io.error("ark supervisor: " + error.message);
        }
        return true;
    }

    public string handle(string message) {
        if (message == protocol.ping()) {
            return protocol.pong();
        }
        if (!string.hasPrefix(message, "ARK/1 REQUEST ")) {
            return protocol.unsupportedRequest();
        }
        try {
            json.Value request = protocol.decodeRequest(message);
            string action = json.asString(json.get(request, "action"));
            string target = json.asString(json.get(request, "target"));
            if (action == "shutdown") {
                this.closing = true;
                return protocol.reply(json.fromString("Supervisor stopped."));
            }
            if (action == "list") {
                return protocol.reply(this.manager.list(target));
            }
            if (action == "inspect") {
                return protocol.reply(this.manager.inspect(target));
            }
            if (action == "run" || action == "create") {
                string name = json.asString(json.get(request, "name"));
                return protocol.reply(json.fromString(this.manager.create(target, name, action == "run")));
            }
            return protocol.reply(this.manager.action(action, target));
        } catch (Error error) {
            return protocol.failure(error.message);
        }
    }
}

private void clearStale(unix.Root directory, string endpoint, uint32 uid) {
    if (!fs.exists(endpoint)) {
        return;
    }
    string name = path.basename(endpoint);
    privatePaths.verify(unix.statAt(directory, name, false), uid, 49152, endpoint);
    try {
        socket.Connection connection = socket.connectUnix(endpoint);
        if (!connection.isNull) {
            socket.close(connection);
        }
    } catch (Error error) {
        if (string.hasSuffix(error.message, "connect: connection refused")) {
            unix.remove(directory, name);
            return;
        }
        throw error;
    }
    throw new Error("control socket endpoint is already in use");
}

public void serve(string endpoint, uint32 uid) {
    string parent = privatePaths.directory(path.dirname(endpoint), uid, false);
    string socketPath = path.join(parent, path.basename(endpoint));
    unix.Root socketDirectory = unix.openRoot(parent);
    try {
        unix.File socketLease = privatePaths.lock(socketDirectory, path.basename(endpoint) + ".lock",
            "another supervisor owns this socket");
        try {
            string directory = metadata.dataPath(uid);
            unix.Root root = unix.openRoot(directory);
            try {
                unix.File storeLease = privatePaths.lock(root, "supervisor.lock", "another supervisor owns this store");
                try {
                    lifecycle.Manager manager = new lifecycle.Manager(directory, root, uid);
                    Server server = new Server(manager);
                    clearStale(socketDirectory, socketPath, uid);
                    unixTransport.serve(socketPath, uid, server.handle, server.tick);
                    unix.remove(socketDirectory, path.basename(socketPath));
                } finally {
                    unix.close(storeLease);
                }
            } finally {
                unix.close(root);
            }
        } finally {
            unix.close(socketLease);
        }
    } finally {
        unix.close(socketDirectory);
    }
}
