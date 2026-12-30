package unixTransport;

use "std:socket";
use "std:string";
use "std:time";

private int requestLimit() {
    return 8192;
}

private int responseLimit() {
    return 4194304;
}

private int64 exchangeTimeoutMs() {
    return 2000;
}

private int64 remainingTime(int64 deadline) {
    int64 remaining = deadline - time.nowMilliSec();
    if (remaining <= 0) {
        throw new Error("control exchange timed out");
    }
    return remaining;
}

private void awaitReady(socket.Interest interest, int64 deadline) {
    if (socket.wait([interest], remainingTime(deadline))[0] == 0) {
        throw new Error("control exchange timed out");
    }
}

private void verifyPeer(socket.Connection connection, uint32 uid) {
    if (socket.uid(socket.peer(connection)) != uid) {
        throw new Error("control socket peer belongs to a different user");
    }
}

// One frame per direction, delimited by shutting down the write side.
private void writeFrame(socket.Connection connection, string frame, int64 deadline, int limit) {
    Array<uint8> bytes = string.bytes(frame);
    if (bytes.length == 0 || bytes.length > limit) {
        throw new Error("invalid control frame size");
    }
    socket.Interest writable = socket.writable(connection);
    int written = 0;
    while (written < bytes.length) {
        awaitReady(writable, deadline);
        int end = written + 65536;
        if (end > bytes.length) {
            end = bytes.length;
        }
        written += socket.write(connection, bytes.slice(written, end));
    }
    socket.shutdownWrite(connection);
}

private string readFrame(socket.Connection connection, int64 deadline, int limit) {
    Array<uint8> bytes = [];
    socket.Interest readable = socket.readable(connection);
    while (true) {
        awaitReady(readable, deadline);
        socket.ReadResult result = socket.read(connection, limit + 1 - bytes.length);
        if (socket.wouldBlock(result)) {
            continue;
        }
        Array<uint8> chunk = socket.data(result);
        if (chunk.length == 0) {
            if (bytes.length == 0) {
                throw new Error("control peer closed without a frame");
            }
            return string.fromBytes(bytes);
        }
        if (bytes.length + chunk.length > limit) {
            throw new Error("control frame exceeds size limit");
        }
        for each (uint8 byte in chunk) {
            bytes.push(byte);
        }
    }
    throw new Error("control exchange ended without a frame");
}

public string request(string endpoint, uint32 uid, string message, int64 responseTimeout) {
    int64 deadline = time.nowMilliSec() + exchangeTimeoutMs();
    socket.Connection connection = socket.connectUnix(endpoint);
    while (connection.isNull) {
        int64 remaining = remainingTime(deadline);
        if (remaining < 10) {
            time.sleep((int) remaining);
        } else {
            time.sleep(10);
        }
        connection = socket.connectUnix(endpoint);
    }
    try {
        verifyPeer(connection, uid);
        writeFrame(connection, message, deadline, requestLimit());
        return readFrame(connection, time.nowMilliSec() + responseTimeout, responseLimit());
    } finally {
        socket.close(connection);
    }
}

public void serve(string endpoint, uint32 uid, string(string) handle, bool() tick) {
    socket.Listener listener = socket.bindUnix(endpoint);
    try {
        socket.listen(listener, 16);
        Array<socket.Interest> interests = [socket.readable(listener)];
        while (tick()) {
            if (socket.wait(interests, 500)[0] == 0) {
                continue;
            }
            socket.Connection connection = socket.accept(listener);
            if (connection.isNull) {
                continue;
            }
            try {
                verifyPeer(connection, uid);
                int64 deadline = time.nowMilliSec() + exchangeTimeoutMs();
                string message = readFrame(connection, deadline, requestLimit());
                string response = handle(message);
                writeFrame(connection, response, time.nowMilliSec() + exchangeTimeoutMs(), responseLimit());
            } catch (Error error) {
                // An invalid or disconnected client only ends its own exchange.
            } finally {
                socket.close(connection);
            }
        }
    } finally {
        socket.close(listener);
    }
}
