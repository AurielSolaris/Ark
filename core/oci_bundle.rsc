package oci;

use "rune:unix";
use "./core/workspace.rsc";
use "./host/identity.rsc";
use "std:fs";
use "std:json";
use "std:path";
use "std:string";

public struct Bundle {
    string directory;
    string id;
}

public struct Process {
    Array<string> args;
    Array<string> env;
    string cwd;
}

public struct Annotations {
    string project;
    string service;
    string image;
    string digest;
}

private string annotationsField(Annotations labels) {
    if (labels.image == "") {
        return "";
    }
    json.Value encoded = json.fromObject(
        ["io.ark.compose.project", "io.ark.compose.service", "io.ark.image.reference", "io.ark.image.digest"],
        [json.fromString(labels.project), json.fromString(labels.service),
         json.fromString(labels.image), json.fromString(labels.digest)]);
    return "  \"annotations\": " + json.stringify(encoded) + ",\n";
}

private string jsonStrings(Array<string> values) {
    Array<json.Value> encoded = [];
    for each (string value in values) {
        encoded.push(json.fromString(value));
    }
    return json.stringify(json.fromArray(encoded));
}

private string configJSON(string rootfs, Process workload, identity.Caller ids, Annotations labels, string cgroup) {
    return "{\n"
        + "  \"ociVersion\": \"1.1.0\",\n"
        + annotationsField(labels)
        + "  \"root\": {\"path\": " + json.stringify(json.fromString(rootfs)) + ", \"readonly\": true},\n"
        + "  \"process\": {\n"
        + "    \"terminal\": false, \"user\": {\"uid\": 0, \"gid\": 0}, \"cwd\": "
        + json.stringify(json.fromString(workload.cwd)) + ",\n"
        + "    \"env\": " + jsonStrings(workload.env) + ", \"args\": " + jsonStrings(workload.args) + ",\n"
        + "    \"noNewPrivileges\": true, \"capabilities\": {\n"
        + "      \"bounding\": [], \"effective\": [], \"inheritable\": [], \"permitted\": [], \"ambient\": []\n"
        + "    }\n"
        + "  },\n"
        + "  \"mounts\": [{\"destination\": \"/dev\", \"type\": \"tmpfs\", \"source\": \"tmpfs\",\n"
        + "               \"options\": [\"nosuid\", \"noexec\", \"mode=755\"]}],\n"
        + "  \"linux\": {" + cgroupField(cgroup) + "\"namespaces\": [{\"type\": \"pid\"}, {\"type\": \"mount\"},\n"
        + "                           {\"type\": \"ipc\"}, {\"type\": \"uts\"}, {\"type\": \"network\"}, {\"type\": \"user\"}],\n"
        + "              \"uidMappings\": [{\"containerID\": 0, \"hostID\": " + (string)ids.uid + ", \"size\": 1}],\n"
        + "              \"gidMappings\": [{\"containerID\": 0, \"hostID\": " + (string)ids.gid + ", \"size\": 1}]}\n"
        + "}\n";
}

private string cgroupField(string cgroup) {
    if (cgroup == "") {
        return "";
    }
    return "\"cgroupsPath\": " + json.stringify(json.fromString(cgroup)) + ", ";
}

private string validate(string rootfs, Process workload) {
    if (workload.args.length == 0 || workload.args[0] == "" || !string.hasPrefix(workload.cwd, "/")) {
        throw new ArgumentError("an executable and absolute container working directory are required");
    }
    string resolved = unix.realPath(rootfs);
    if (resolved == "/" || !fs.isDir(resolved)) {
        throw new ArgumentError("supply a local root filesystem directory other than the host root");
    }
    unix.Root fixture = unix.openRoot(resolved);
    try {
        uint32 mode = unix.mode(unix.statAt(fixture, "dev", false));
        if ((mode & 61440) != 16384) {
            throw new ArgumentError("the root filesystem must contain a dev directory");
        }
    } finally {
        unix.close(fixture);
    }

    return resolved;
}

public void configureManaged(string directory, Process workload, Annotations labels, string cgroup) {
    string rootfs = path.join(directory, "rootfs");
    if (validate(rootfs, workload) != rootfs) {
        throw new ArgumentError("managed rootfs must reside within its bundle");
    }
    fs.writeFile(path.join(directory, "config.json"),
        configJSON("rootfs", workload, identity.caller(), labels, cgroup));
}

public Bundle create(string rootfs, Process workload, Annotations labels) {
    string resolved = validate(rootfs, workload);
    identity.Caller ids = identity.caller();
    string directory = workspace.create();
    try {
        fs.writeFile(path.join(directory, "config.json"), configJSON(resolved, workload, ids, labels, ""));
        return Bundle{directory: directory, id: path.basename(directory)};
    } catch (Error error) {
        workspace.remove(directory);
        throw error;
    }
}

public void remove(Bundle bundle) {
    workspace.remove(bundle.directory);
}
