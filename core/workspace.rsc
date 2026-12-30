package workspace;

use "rune:unix";
use "std:crypto";
use "std:fs";
use "std:path";

public string create() {
    return createIn(unix.realPath(fs.tempDir()));
}

public string createIn(string base) {
    string name = "ark-" + crypto.randomText();
    unix.Root temp = unix.openRoot(base);
    try {
        unix.mkdir(temp, name, 448); // 0700
    } finally {
        unix.close(temp);
    }
    return path.join(base, name);
}

private void makeRemovable(unix.Root root, string directory, string relative, uint32 owner) {
    unix.Metadata info = unix.statAt(root, relative, false);
    uint32 mode = unix.mode(info);
    if ((mode & 61440) != 16384 || unix.uid(info) != owner) {
        return;
    }
    // Only owner permissions on directories in the private workspace need
    // changing. Files and symlinks can be unlinked through their parent.
    if ((mode & 448) != 448) {
        unix.chmodAt(root, relative, (mode & 4095) | 448, false);
    }
    for each (string entry in fs.readDir(path.join(directory, relative))) {
        makeRemovable(root, directory, path.join(relative, entry), owner);
    }
}

public void remove(string directory) {
    try {
        fs.removeAll(directory);
    } catch (Error error) {
        // OCI layers may create nonwritable directories containing files.
        // Keep the common cleanup path fast and retry only after a failure.
        unix.Root root = unix.openRoot(directory);
        try {
            uint32 owner = unix.uid(unix.statAt(root, ".", false));
            makeRemovable(root, directory, ".", owner);
        } finally {
            unix.close(root);
        }
        fs.removeAll(directory);
    }
}
