package privatePaths;

use "rune:unix";
use "std:fs";
use "std:path";

public void verify(unix.Metadata info, uint32 uid, uint32 kind, string label) {
    uint32 mode = unix.mode(info);
    if (unix.uid(info) != uid || (mode & 61440) != kind || (mode & 63) != 0) {
        throw new Error(label + " must be private and owned by the current user");
    }
}

public string directory(string filename, uint32 uid, bool create) {
    string resolved = unix.realPath(path.dirname(filename));
    string name = path.basename(filename);
    unix.Root parent = unix.openRoot(resolved);
    try {
        checkChild(parent, resolved, name, uid, create);
        return path.join(resolved, name);
    } finally {
        unix.close(parent);
    }
}

public void checkChild(unix.Root parent, string base, string name, uint32 uid, bool create) {
    string filename = path.join(base, name);
    if (create && !fs.exists(filename)) {
        try {
            unix.mkdir(parent, name, 448);
        } catch (Error error) {
            if (!fs.exists(filename)) {
                throw error;
            }
        }
    }
    verify(unix.statAt(parent, name, false), uid, 16384, filename);
}

public unix.File lock(unix.Root root, string filename, string busy) {
    unix.File lease = unix.openLock(root, filename, 384);
    if (!unix.tryLock(lease, true)) {
        unix.close(lease);
        throw new Error(busy);
    }
    return lease;
}
