package config;

use "std:fs";
use "std:json";
use "std:string";

public struct Settings {
    string dataRoot;
    string runtimeExecutable;
}

public Settings defaults() {
    return Settings{dataRoot: "/var/lib/ark", runtimeExecutable: "crun"};
}

public Settings loadSettings(string filename) {
    json.Value document = json.parse(fs.readFile(filename));
    if (json.kind(document) != "object") {
        throw new ArgumentError("configuration must be a JSON object");
    }

    Settings initial = defaults();
    string dataRoot = initial.dataRoot;
    string runtimeExecutable = initial.runtimeExecutable;
    for each (string key in json.keys(document)) {
        if (key != "dataRoot" && key != "runtimeExecutable") {
            throw new ArgumentError("unknown setting " + json.stringify(json.fromString(key)));
        }
        json.Value entry = json.get(document, key);
        if (json.kind(entry) != "string") {
            throw new ArgumentError(key + " must be a string");
        }
        string value = json.asString(entry);
        if (value == "" || string.contains(value, "\u{0}")) {
            throw new ArgumentError(key + " must be nonempty and contain no NUL bytes");
        }
        if (key == "dataRoot") {
            if (!string.hasPrefix(value, "/")) {
                throw new ArgumentError("dataRoot must be an absolute path");
            }
            dataRoot = value;
        } else {
            if (string.contains(value, "/") && !string.hasPrefix(value, "/")) {
                throw new ArgumentError("runtimeExecutable must be a command name or an absolute path");
            }
            runtimeExecutable = value;
        }
    }
    return Settings{dataRoot: dataRoot, runtimeExecutable: runtimeExecutable};
}

public json.Value settingsJSON(Settings settings) {
    return json.fromObject(["dataRoot", "runtimeExecutable"],
        [json.fromString(settings.dataRoot), json.fromString(settings.runtimeExecutable)]);
}
