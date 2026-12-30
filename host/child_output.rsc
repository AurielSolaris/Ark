package childOutput;

use "rune:unix";
use "std:string";

private string readCapture(unix.Child child, bool stderr) {
    Array<uint8> bytes = [];
    int64 offset = 0;
    while (true) {
        Array<uint8> chunk;
        if (stderr) {
            chunk = unix.readStderr(child, offset, 65536);
        } else {
            chunk = unix.readStdout(child, offset, 65536);
        }
        if (chunk.length == 0) {
            return string.fromBytes(bytes);
        }
        offset += (int64)chunk.length;
        for each (uint8 value in chunk) {
            bytes.push(value);
        }
    }
    throw new Error("child process capture ended unexpectedly");
}

public string capture(string executable, Array<string> args, int64 timeout, string label) {
    Array<string> overrides = [];
    unix.Child child = unix.spawn(executable, args, "", overrides, true, "null", "capture", "capture", false);
    try {
        unix.Exit result = unix.wait(child, timeout);
        string kind = unix.exitKind(result);
        if (kind == "timeout") {
            throw new Error(label + " timed out");
        }
        if (kind != "exited") {
            throw new Error(label + " " + kind + " " + unix.exitMessage(result));
        }
        if (unix.exitCode(result) != 0) {
            string detail = string.trimSpace(readCapture(child, true));
            if (detail == "") {
                detail = label + " exited with status " + (string) unix.exitCode(result);
            }
            throw new Error(detail);
        }
        return readCapture(child, false);
    } finally {
        unix.close(child);
    }
}
