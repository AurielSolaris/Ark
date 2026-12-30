package compose;

use "./core/workload.rsc";
use "./host/child_output.rsc";
use "std:fs";
use "std:json";
use "std:process";

public struct Service {
    string name;
    string image;
    bool build;
}

public struct Project {
    string name;
    Array<Service> services;
}

private string invoke(Array<string> args, int64 timeout) {
    string helper = process.env("ARK_COMPOSE_HELPER");
    if (helper == "" || !fs.isFile(helper)) {
        throw new Error("build ark-compose alongside the Ark launcher");
    }
    return childOutput.capture(helper, args, timeout, "Compose helper");
}

public string inspectJSON(string filename) {
    return invoke([filename], 15000);
}

public workload.Prepared prepare(string filename, string service, string directory) {
    return workload.decode(json.parse(prepareJSON(filename, service, directory)));
}

public string prepareJSON(string filename, string service, string directory) {
    return invoke(["prepare", filename, service, directory], -1);
}

public string prepareImageJSON(string image, string directory, Array<string> command) {
    Array<string> args = ["prepare-image", image, directory];
    for each (string argument in command) {
        args.push(argument);
    }
    return invoke(args, -1);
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


public struct ImageEntry {
    string reference;
    string digest;
    string platform;
}

public string imageListJSON() {
    return invoke(["images", "list"], 5000);
}

public string imageInspectJSON(string reference) {
    return invoke(["images", "inspect", reference], 5000);
}

public string imageRemoveJSON(string reference) {
    return invoke(["images", "remove", reference], -1);
}

public string imagePruneJSON() {
    return invoke(["images", "prune"], -1);
}

public Array<ImageEntry> images() {
    Array<ImageEntry> entries = [];
    for each (json.Value item in json.items(json.parse(imageListJSON()))) {
        entries.push(ImageEntry{reference: json.asString(json.get(item, "reference")),
            digest: json.asString(json.get(item, "digest")), platform: json.asString(json.get(item, "platform"))});
    }
    return entries;
}
