package containers;

use "./config/settings.rsc";
use "./modules/runtime/crun/adapter.rsc";
use "rune:unix";
use "std:fs";
use "std:json";
use "std:path";
use "std:process";
use "std:string";
use "std:time";

private void verifyDirectory(unix.Metadata meta, uint32 uid, string label) {
    uint32 mode = unix.mode(meta);
    if (unix.uid(meta) != uid || (mode & 61440) != 16384 || (mode & 63) != 0) {
        throw new Error(label + " must be a private directory owned by the current user");
    }
}

public string stateDirectory(uint32 uid, bool create) {
    string base = process.env("XDG_RUNTIME_DIR");
    if (base == "") {
        if (create) {
            return "";
        }
        throw new Error("Set XDG_RUNTIME_DIR to see containers in this session.");
    }
    if (!string.hasPrefix(base, "/")) {
        throw new Error("XDG_RUNTIME_DIR must be an absolute path.");
    }
    unix.Root parent = unix.openRoot(base);
    try {
        verifyDirectory(unix.statAt(parent, ".", true), uid, "XDG_RUNTIME_DIR");
        string name = "ark-crun";
        string directory = path.join(base, name);
        if (!fs.exists(directory)) {
            if (!create) {
                return "";
            }
            try {
                unix.mkdir(parent, name, 448); // 0700
            } catch (Error error) {
                if (!fs.exists(directory)) {
                    throw error;
                }
            }
        }
        verifyDirectory(unix.statAt(parent, name, false), uid, directory);
        return directory;
    } finally {
        unix.close(parent);
    }
}

public struct Container {
    string id;
    string status;
    int pid;
    string project;
    string service;
    string image;
    string digest;
}

private bool validID(string id) {
    if (!string.hasPrefix(id, "ark-")) {
        return false;
    }
    Array<uint8> bytes = string.bytes(id);
    if (bytes.length != 30) {
        return false;
    }
    for (int i = 4; i < bytes.length; i++) {
        uint8 c = bytes[i];
        if (!(c >= 65 && c <= 90) && !(c >= 50 && c <= 55)) {
            return false;
        }
    }
    return true;
}

private string annotation(json.Value labels, string key) {
    if (json.kind(labels) == "object" && json.has(labels, key)) {
        return json.asString(json.get(labels, key));
    }
    return "";
}

private json.Value annotations(json.Value row) {
    if (json.has(row, "annotations")) {
        return json.get(row, "annotations");
    }
    // Some crun versions include annotations only in state output. The
    // label source is the configuration in the private bundle we created.
    string file = path.join(json.asString(json.get(row, "bundle")), "config.json");
    try {
        if (fs.isFile(file)) {
            json.Value configuration = json.parse(fs.readFile(file));
            return json.get(configuration, "annotations");
        }
    } catch (Error error) {
        // A foreground container can exit and remove its bundle after list.
    }
    return json.nullValue();
}

public Array<Container> list(uint32 uid) {
    string directory = stateDirectory(uid, false);
    Array<Container> entries = [];
    if (directory == "") {
        return entries;
    }
    string executable = config.defaults().runtimeExecutable;
    json.Value state = json.parse(crun.listJSON(executable, directory));
    for each (json.Value row in json.items(state)) {
        string id = json.asString(json.get(row, "id"));
        if (!validID(id)) {
            continue;
        }
        json.Value labels = annotations(row);
        entries.push(Container{id: id, status: json.asString(json.get(row, "status")),
            pid: json.asInt(json.get(row, "pid")),
            project: annotation(labels, "io.ark.compose.project"),
            service: annotation(labels, "io.ark.compose.service"),
            image: annotation(labels, "io.ark.image.reference"),
            digest: annotation(labels, "io.ark.image.digest")});
    }
    return entries;
}

public string listJSON(uint32 uid) {
    Array<json.Value> rows = [];
    for each (Container entry in list(uid)) {
        rows.push(json.fromObject(["id", "status", "pid", "project", "service", "image", "digest"],
            [json.fromString(entry.id), json.fromString(entry.status), json.fromInt(entry.pid),
             json.fromString(entry.project), json.fromString(entry.service), json.fromString(entry.image),
             json.fromString(entry.digest)]));
    }
    return json.stringify(json.fromArray(rows));
}

private string containerDirectory(uint32 uid, string id) {
    if (!validID(id)) {
        throw new ArgumentError("expected a full Ark container ID from ark ps");
    }
    string directory = stateDirectory(uid, false);
    if (directory == "") {
        throw new Error("container " + id + " is not present in this session");
    }
    return directory;
}

public string inspectJSON(uint32 uid, string id) {
    return crun.stateJSON(config.defaults().runtimeExecutable, containerDirectory(uid, id), id);
}

public string requestStop(uint32 uid, string id) {
    string detail = string.trimSpace(crun.terminate(config.defaults().runtimeExecutable, containerDirectory(uid, id), id));
    if (detail != "") {
        return detail;
    }
    return "Sent SIGTERM to " + id + ".";
}

private bool hasActiveContainer(uint32 uid, string id) {
    for each (Container entry in list(uid)) {
        if (entry.id == id && entry.status != "stopped") {
            return true;
        }
    }
    return false;
}

public void stop(uint32 uid, string id) {
    string detail = requestStop(uid, id);
    int64 deadline = time.nowMilliSec() + 10000;
    while (hasActiveContainer(uid, id)) {
        if (time.nowMilliSec() >= deadline) {
            throw new Error(detail + " The container did not stop within 10 seconds.");
        }
        time.sleep(100);
    }
}
