package metadata;

use "./host/private_paths.rsc";
use "rune:unix";
use "std:crypto";
use "std:fs";
use "std:io";
use "std:json";
use "std:path";
use "std:process";
use "std:string";

public struct Record {
    string id;
    string name;
    string project;
    string service;
    string image;
    string digest;
    string boot;
    string runtimeId;
    string status;
    string cgroup;
    string error;
    int64 createdAt;
    int64 startedAt;
    int64 startedBootMs;
    int exitCode;
    int exitSignal;
}

public bool validID(string id) {
    Array<uint8> bytes = string.bytes(id);
    if (bytes.length != 30 || !string.hasPrefix(id, "ark-")) {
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

public bool validName(string name) {
    Array<uint8> bytes = string.bytes(name);
    if (bytes.length < 1 || bytes.length > 100) {
        return false;
    }
    for each (uint8 c in bytes) {
        if (!(c >= 65 && c <= 90) && !(c >= 97 && c <= 122) &&
            !(c >= 48 && c <= 57) && c != 45 && c != 46 && c != 95) {
            return false;
        }
    }
    return name != "." && name != "..";
}

public string bootID() {
    string boot = string.trimSpace(fs.readFile("/proc/sys/kernel/random/boot_id"));
    if (!validName(boot)) {
        throw new Error("invalid Linux boot ID");
    }
    return boot;
}

public string dataPath(uint32 uid) {
    string base = process.env("XDG_DATA_HOME");
    if (!string.hasPrefix(base, "/")) {
        string home = process.env("HOME");
        if (!string.hasPrefix(home, "/")) {
            throw new Error("HOME must be absolute to locate the supervisor store");
        }
        base = path.join(home, ".local/share");
    }
    fs.mkdirAll(base);
    // The outer Ark directory is shared with the image store.
    string ark = privatePaths.directory(path.join(base, "ark"), uid, true);
    return privatePaths.directory(path.join(ark, "supervisor-v1"), uid, true);
}

public string incoming(string directory, uint32 uid) {
    return privatePaths.directory(path.join(directory, "incoming"), uid, true);
}

public string bundle(string directory, string id) {
    return path.join(directory, "bundles/" + id);
}

public string attempt(string directory, Record entry) {
    return path.join(bundle(directory, entry.id), entry.runtimeId);
}

public string runtimeRoot(string directory, string boot) {
    return path.join(directory, "runtime/" + boot);
}

private json.Value optionalCode(int value) {
    if (value < 0) {
        return json.nullValue();
    }
    return json.fromInt(value);
}

public json.Value encode(Record entry, string directory) {
    return json.fromObject(
        ["version", "id", "name", "project", "service", "image", "digest", "bundle", "boot",
         "runtimeId", "status", "cgroup", "error", "createdAtMs", "startedAtMs", "startedBootMs", "exitCode", "exitSignal"],
        [json.fromInt(1), json.fromString(entry.id), json.fromString(entry.name), json.fromString(entry.project),
         json.fromString(entry.service), json.fromString(entry.image), json.fromString(entry.digest),
         json.fromString(bundle(directory, entry.id)), json.fromString(entry.boot), json.fromString(entry.runtimeId),
         json.fromString(entry.status), json.fromString(entry.cgroup), json.fromString(entry.error),
         json.fromInt64(entry.createdAt), json.fromInt64(entry.startedAt), json.fromInt64(entry.startedBootMs), optionalCode(entry.exitCode),
         optionalCode(entry.exitSignal)]);
}

private string field(json.Value row, string key) {
    return json.asString(json.get(row, key));
}

private int code(json.Value value) {
    if (json.kind(value) == "null") {
        return -1;
    }
    return json.asInt(value);
}

private Record decode(json.Value row, string id) {
    Record entry = Record{id: field(row, "id"), name: field(row, "name"), project: field(row, "project"),
        service: field(row, "service"), image: field(row, "image"), digest: field(row, "digest"),
        boot: field(row, "boot"), runtimeId: field(row, "runtimeId"), status: field(row, "status"),
        cgroup: field(row, "cgroup"), error: field(row, "error"),
        createdAt: json.asInt64(json.get(row, "createdAtMs")), startedAt: json.asInt64(json.get(row, "startedAtMs")),
        startedBootMs: 0, exitCode: code(json.get(row, "exitCode")), exitSignal: code(json.get(row, "exitSignal"))};
    if (json.has(row, "startedBootMs")) {
        entry.startedBootMs = json.asInt64(json.get(row, "startedBootMs"));
    }
    if (json.asInt(json.get(row, "version")) != 1 || entry.id != id ||
        !validName(entry.boot) || (entry.runtimeId != "" && !validID(entry.runtimeId))) {
        throw new Error("invalid metadata for " + id);
    }
    return entry;
}

private string relative(string id) {
    return "containers/" + id + ".json";
}

public void save(unix.Root root, string directory, Record entry) {
    string temp = "containers/.tmp-" + crypto.randomText();
    unix.File file = unix.createExclusive(root, temp, 384);
    bool renamed = false;
    try {
        Array<uint8> data = string.bytes(json.stringify(encode(entry, directory)) + "\n");
        if (unix.writeAt(file, 0, data) != data.length) {
            throw new Error("short metadata write for " + entry.id);
        }
        unix.sync(file);
        unix.rename(root, temp, relative(entry.id));
        renamed = true;
        unix.syncDir(root, "containers");
    } finally {
        unix.close(file);
        if (!renamed) {
            unix.remove(root, temp);
        }
    }
}

public void erase(unix.Root root, string id) {
    unix.remove(root, relative(id));
    unix.syncDir(root, "containers");
}

public Record read(string directory, string id) {
    return decode(json.parse(fs.readFile(path.join(directory, relative(id)))), id);
}

public Array<Record> load(unix.Root root, string directory) {
    Array<Record> entries = [];
    for each (string filename in fs.readDir(path.join(directory, "containers"))) {
        if (string.hasPrefix(filename, ".tmp-")) {
            unix.remove(root, "containers/" + filename);
            continue;
        }
        string id = string.trimSuffix(filename, ".json");
        if (validID(id) && filename != id) {
            try {
                entries.push(read(directory, id));
            } catch (Error error) {
                // Leave the record available for recovery without preventing
                // other containers from being managed.
                io.error("ark supervisor: could not read " + filename + ": " + error.message);
            }
        }
    }
    return entries;
}
