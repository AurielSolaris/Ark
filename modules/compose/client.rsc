package compose;

use "./core/oci_bundle.rsc";
use "rune:unix";
use "std:fs";
use "std:json";
use "std:process";
use "std:string";

public struct Service {
    string name;
    string image;
    bool build;
}

public struct Project {
    string name;
    Array<Service> services;
}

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
    throw new Error("Compose helper capture ended unexpectedly");
}

private string invoke(Array<string> args, int64 timeout) {
    string helper = process.env("ARK_COMPOSE_HELPER");
    if (helper == "" || !fs.isFile(helper)) {
        throw new Error("build ark-compose alongside the Ark launcher to inspect Compose files");
    }
    Array<string> overrides = [];
    unix.Child child = unix.spawn(helper, args, "", overrides, true, "null", "capture", "capture", false);
    try {
        unix.Exit result = unix.wait(child, timeout);
        string kind = unix.exitKind(result);
        if (kind == "timeout") {
            throw new Error("Compose helper timed out");
        }
        if (kind != "exited") {
            throw new Error("Compose helper " + kind + " " + unix.exitMessage(result));
        }
        if (unix.exitCode(result) != 0) {
            throw new Error(string.trimSpace(readCapture(child, true)));
        }
        return readCapture(child, false);
    } finally {
        unix.close(child);
    }
}

public string inspectJSON(string filename) {
    return invoke([filename], 15000);
}

private Array<string> strings(json.Value values) {
    Array<string> decoded = [];
    for each (json.Value value in json.items(values)) {
        decoded.push(json.asString(value));
    }
    return decoded;
}

public oci.Process prepare(string filename, string service, string directory) {
    json.Value result = json.parse(invoke(["prepare", filename, service, directory], -1));
    return oci.Process{args: strings(json.get(result, "args")), env: strings(json.get(result, "env")),
        cwd: json.asString(json.get(result, "cwd"))};
}

public Project load(string filename) {
    json.Value result = json.parse(inspectJSON(filename));
    Array<Service> services = [];
    for each (json.Value item in json.items(json.get(result, "services"))) {
        services.push(Service{name: json.asString(json.get(item, "name")),
            image: json.asString(json.get(item, "image")), build: json.asBool(json.get(item, "build"))});
    }
    return Project{name: json.asString(json.get(result, "name")), services: services};
}
