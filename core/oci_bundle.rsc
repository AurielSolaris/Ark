package oci;

use "rune:unix";
use "std:crypto";
use "std:fs";
use "std:json";
use "std:path";
use "std:string";

public struct Bundle {
    string directory;
    string id;
}

private string configJSON(string rootfs, Array<string> argv) {
    Array<json.Value> arguments = [];
    for each (string argument in argv) {
        arguments.push(json.fromString(argument));
    }
    return "{\n"
        + "  \"ociVersion\": \"1.1.0\",\n"
        + "  \"root\": {\"path\": " + json.stringify(json.fromString(rootfs)) + ", \"readonly\": true},\n"
        + "  \"process\": {\n"
        + "    \"terminal\": false, \"user\": {\"uid\": 0, \"gid\": 0}, \"cwd\": \"/\",\n"
        + "    \"env\": [\"PATH=/usr/bin:/bin\"], \"args\": " + json.stringify(json.fromArray(arguments)) + ",\n"
        + "    \"noNewPrivileges\": true, \"capabilities\": {\n"
        + "      \"bounding\": [], \"effective\": [], \"inheritable\": [], \"permitted\": [], \"ambient\": []\n"
        + "    }\n"
        + "  },\n"
        + "  \"mounts\": [{\"destination\": \"/dev\", \"type\": \"tmpfs\", \"source\": \"tmpfs\",\n"
        + "               \"options\": [\"nosuid\", \"noexec\", \"mode=755\"]}],\n"
        + "  \"linux\": {\"namespaces\": [{\"type\": \"pid\"}, {\"type\": \"mount\"},\n"
        + "                           {\"type\": \"ipc\"}, {\"type\": \"uts\"}, {\"type\": \"network\"}]}\n"
        + "}\n";
}

public Bundle create(string rootfs, Array<string> argv) {
    if (argv.length == 0 || !string.hasPrefix(argv[0], "/") || argv[0] == "/") {
        throw new ArgumentError("the fixture command must be an absolute path inside the root filesystem");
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

    string base = unix.realPath(fs.tempDir());
    string id = "ark-" + crypto.randomText();
    string directory = path.join(base, id);
    unix.Root temp = unix.openRoot(base);
    try {
        unix.mkdir(temp, id, 448); // 0700
    } finally {
        unix.close(temp);
    }
    try {
        fs.writeFile(path.join(directory, "config.json"), configJSON(resolved, argv));
        return Bundle{directory: directory, id: id};
    } catch (Error error) {
        fs.removeAll(directory);
        throw error;
    }
}

public void remove(Bundle bundle) {
    fs.removeAll(bundle.directory);
}
