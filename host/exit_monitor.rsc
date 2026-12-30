package exitMonitor;

// The VM can wait only on its own spawned command. OCI create returns
// before init exits, so pin init's wait status in a separate Linux subreaper.
public int run() __C__x86_64 {
    #include <errno.h>
    #include <fcntl.h>
    #include <limits.h>
    #include <stdio.h>
    #include <stdlib.h>
    #include <string.h>
    #include <sys/file.h>
    #include <sys/prctl.h>
    #include <sys/stat.h>
    #include <sys/wait.h>
    #include <unistd.h>

    char *args[32] = {0};
    size_t count = 0;
    FILE *input = fopen("/proc/self/cmdline", "r");
    if (!input) return 125;
    for (; count < 31; ++count) {
        size_t capacity = 0;
        if (getdelim(&args[count], &capacity, '\0', input) < 0) {
            free(args[count]);
            args[count] = NULL;
            break;
        }
    }
    int valid = feof(input) && count >= 3;
    fclose(input);
    if (!valid) return 125;

    // The runtime arguments are assembled by the runtime adapter. This
    // helper runs in the generation directory, opened before exec.
    umask(077);
    int lock = open("create.lock", O_RDWR | O_NOFOLLOW | O_CLOEXEC);
    if (lock < 0 || flock(lock, LOCK_EX) < 0) return 125;
    if (strcmp(args[1], "__oci-command") == 0) {
        pid_t runtime = fork();
        if (runtime < 0) return 125;
        if (runtime == 0) {
            execvp(args[2], &args[2]);
            perror(args[2]);
            _exit(127);
        }
        int commandStatus;
        pid_t result;
        do { result = waitpid(runtime, &commandStatus, 0); } while (result < 0 && errno == EINTR);
        if (result != runtime) return 125;
        if (WIFSIGNALED(commandStatus)) return 128 + WTERMSIG(commandStatus);
        return WEXITSTATUS(commandStatus);
    }
    if (access("pending", F_OK) != 0) return 125;

    int created = 0, status = 0, createCode = 125;
    long init = 0;
    if (prctl(PR_SET_CHILD_SUBREAPER, 1, 0, 0, 0) == 0) {
        pid_t runtime = fork();
        if (runtime == 0) {
            execvp(args[2], &args[2]);
            _exit(127);
        }
        if (runtime > 0) {
            pid_t result;
            do { result = waitpid(runtime, &status, 0); } while (result < 0 && errno == EINTR);
            if (result == runtime && WIFSIGNALED(status)) {
                createCode = 128 + WTERMSIG(status);
            } else if (result == runtime && WIFEXITED(status)) {
                createCode = WEXITSTATUS(status);
            }
            if (createCode == 0) {
                FILE *pidfile = fopen("init.pid", "r");
                if (pidfile) {
                    created = fscanf(pidfile, "%ld", &init) == 1 && init > 1 && init <= INT_MAX;
                    fclose(pidfile);
                }
            }
        }
    }

    const char *ready = created ? "created" : "create-failed";
    int record = open(ready, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    if (record >= 0) {
        if (!created) {
            if (createCode == 0) dprintf(record, "OCI runtime did not publish a valid init PID\n");
            else dprintf(record, "OCI create exited with status %d\n", createCode);
        }
        close(record);
    }
    close(lock);
    if (!created) return 125;

    pid_t result;
    do { result = waitpid((pid_t)init, &status, 0); } while (result < 0 && errno == EINTR);
    if (result != init) return 125;

    if (!WIFEXITED(status) && !WIFSIGNALED(status)) return 125;
    int signal = WIFSIGNALED(status) ? WTERMSIG(status) : 0;
    int code = signal ? 128 + signal : WEXITSTATUS(status);
    int output = open("exit.tmp", O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0600);
    if (output < 0) return 125;
    int saved = dprintf(output, "{\"exitCode\":%d,\"exitSignal\":%d}\n", code, signal) >= 0 &&
                fsync(output) == 0;
    if (close(output) != 0 || !saved || rename("exit.tmp", "exit.json") != 0) return 125;
    int directory = open(".", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (directory >= 0) { fsync(directory); close(directory); }
    return 0;
};
