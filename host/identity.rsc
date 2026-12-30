package identity;

use "std:process";

public struct Caller {
    uint32 uid;
    uint32 gid;
}

public Caller caller() {
    if (!process.hasEnv("ARK_RUN_UID") || !process.hasEnv("ARK_RUN_GID")) {
        throw new Error("launch the runtime command through ark");
    }
    return Caller{uid: (uint32)process.env("ARK_RUN_UID"), gid: (uint32)process.env("ARK_RUN_GID")};
}
