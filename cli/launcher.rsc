package launcher;

use "./cli/help.rsc";
use "./host/exit_monitor.rsc";
use "std:process";

private int launchVM(int entry) __C__x86_64 {
    #include <errno.h>
    #include <limits.h>
    #include <stdio.h>
    #include <stdlib.h>
    #include <string.h>
    #include <sys/stat.h>
    #include <unistd.h>

    char root[PATH_MAX];
    ssize_t size = readlink("/proc/self/exe", root, sizeof(root) - 1);
    if (size < 0 || (size_t)size >= sizeof(root) - 1) {
        fputs("ark: could not locate the launcher\n", stderr);
        return 1;
    }
    root[size] = '\0';
    if (setenv("ARK_LAUNCHER", root, 1) != 0) {
        fputs("ark: could not set launcher path\n", stderr);
        return 1;
    }
    *strrchr(root, '/') = '\0';
    const char *file = "main.rsc";
    if (entry == 3) {
        file = "runtime.rsc";
    } else if (entry == 4) {
        file = "compose.rsc";
    } else if (entry == 5) {
        file = "image.rsc";
    } else if (entry == 6) {
        file = "container.rsc";
    } else if (entry != 0) {
        char uid[32];
        snprintf(uid, sizeof(uid), "%lu", (unsigned long)geteuid());
        if (setenv("ARK_IPC_UID", uid, 1) != 0) {
            perror("ark: set launcher environment");
            return 1;
        }
        umask(077);
        file = entry == 1 ? "control.rsc" : "ui.rsc";
    }

    if (entry == 2 || entry == 4 || entry == 5 || entry == 6) {
        char helper[PATH_MAX];
        int size = snprintf(helper, sizeof(helper), "%s/ark-compose", root);
        if (size < 0 || (size_t)size >= sizeof(helper)) {
            fputs("ark: Compose helper path is too long\n", stderr);
            return 1;
        }
        if (setenv("ARK_COMPOSE_HELPER", helper, 1) != 0) {
            perror("ark: set Compose helper path");
            return 1;
        }
    }
    if (entry != 0 && entry != 5) {
        umask(077);
        char uid[32], gid[32];
        snprintf(uid, sizeof(uid), "%lu", (unsigned long)geteuid());
        snprintf(gid, sizeof(gid), "%lu", (unsigned long)getegid());
        if (setenv("ARK_RUN_UID", uid, 1) != 0 || setenv("ARK_RUN_GID", gid, 1) != 0) {
            perror("ark: set runtime identity");
            return 1;
        }
    }

    char source[PATH_MAX];
    int length = snprintf(source, sizeof(source), "%s/cli/%s", root, file);
    if (length < 0 || (size_t)length >= sizeof(source)) {
        fputs("ark: RuneScript entry point path is too long\n", stderr);
        return 1;
    }
    FILE *arguments = fopen("/proc/self/cmdline", "r");
    if (!arguments) {
        perror("ark: open process arguments");
        return 1;
    }

    // Inline C accepts scalar values. Read the original NUL-delimited argv
    // here so arguments cross the exec boundary without shell parsing.
    char *arg = NULL;
    size_t argCapacity = 0;
    int status = 1;
    size_t count = 5;
    size_t capacity = 16;
    char **command = calloc(capacity, sizeof(*command));
    if (!command) {
        perror("ark: allocate process arguments");
        goto done;
    }
    command[0] = "runescript";
    command[1] = "run";
    command[2] = "--module-dir";
    command[3] = root;
    command[4] = source;

    if (getdelim(&arg, &argCapacity, '\0', arguments) < 0) {
        fputs("ark: could not read launcher arguments\n", stderr);
        goto done;
    }
    while (getdelim(&arg, &argCapacity, '\0', arguments) >= 0) {
        if (count + 1 == capacity) {
            size_t nextCapacity = capacity * 2;
            char **next = realloc(command, nextCapacity * sizeof(*command));
            if (!next) {
                perror("ark: allocate process arguments");
                goto done;
            }
            command = next;
            capacity = nextCapacity;
        }
        command[count++] = arg;
        arg = NULL;
        argCapacity = 0;
    }
    if (!feof(arguments)) {
        perror("ark: read process arguments");
        goto done;
    }

    command[count] = NULL;
    fclose(arguments);
    arguments = NULL;
    execvp(command[0], command);
    int failure = errno;
    perror("ark: launch runescript");
    status = failure == ENOENT ? 127 : 126;

done:
    free(arg);
    for (size_t i = 5; i < count; ++i) {
        free(command[i]);
    }
    free(command);
    if (arguments) fclose(arguments);
    return status;
};

protected int main() {
    Array<string> args = process.args();
    if (args.length == 0 || (args.length == 1 && (args[0] == "--help" || args[0] == "-h"))) {
        help.printHelp();
        return 0;
    }
    if (args.length == 1 && args[0] == "--version") {
        help.printVersion();
        return 0;
    }
    if (args[0] == "__exit-monitor" || args[0] == "__oci-command") {
        return exitMonitor.run();
    }
    if (args[0] == "serve" || args[0] == "ping" || args[0] == "supervisor") {
        return launchVM(1);
    }
    if (args[0] == "ui") {
        return launchVM(2);
    }
    if (args[0] == "runtime") {
        return launchVM(3);
    }
    if (args[0] == "compose") {
        return launchVM(4);
    }
    if (args[0] == "image") {
        return launchVM(5);
    }
    if (args[0] == "container" || args[0] == "ps" || args[0] == "create" ||
        args[0] == "run" || args[0] == "start" || args[0] == "stop" ||
        args[0] == "restart" || args[0] == "kill" || args[0] == "rm" || args[0] == "inspect") {
        return launchVM(6);
    }
    return launchVM(0);
}
