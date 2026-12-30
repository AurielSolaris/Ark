package workspace;

use "rune:unix";
use "std:crypto";
use "std:fs";
use "std:path";

public string create() {
    string base = unix.realPath(fs.tempDir());
    string name = "ark-" + crypto.randomText();
    unix.Root temp = unix.openRoot(base);
    try {
        unix.mkdir(temp, name, 448); // 0700
    } finally {
        unix.close(temp);
    }
    return path.join(base, name);
}

public void remove(string directory) {
    fs.removeAll(directory);
}
