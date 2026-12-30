package main;

use "./modules/compose/client.rsc";
use "std:io";
use "std:process";

protected int main() {
    Array<string> args = process.args();
    string usage = "Usage: ark image ls | ark image inspect REFERENCE | ark image rm REFERENCE | ark image prune";
    if (args.length == 2 && (args[1] == "--help" || args[1] == "-h")) {
        trace(usage);
        return 0;
    }
    try {
        if (args.length == 2 && (args[1] == "ls" || args[1] == "list")) {
            io.print(compose.imageListJSON());
            return 0;
        }
        if (args.length == 3 && args[1] == "inspect" && args[2] != "") {
            io.print(compose.imageInspectJSON(args[2]));
            return 0;
        }
        if (args.length == 3 && (args[1] == "rm" || args[1] == "remove") && args[2] != "") {
            io.print(compose.imageRemoveJSON(args[2]));
            return 0;
        }
        if (args.length == 2 && args[1] == "prune") {
            io.print(compose.imagePruneJSON());
            return 0;
        }
    } catch (Error error) {
        io.error("ark image: " + error.message);
        return 1;
    }
    io.error(usage);
    return 2;
}
