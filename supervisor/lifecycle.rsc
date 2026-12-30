package lifecycle;

use "./config/settings.rsc";
use "./core/oci_bundle.rsc";
use "./core/workspace.rsc";
use "./host/private_paths.rsc";
use "./core/workload.rsc";
use "./modules/runtime/crun/adapter.rsc";
use "./supervisor/metrics.rsc";
use "./supervisor/store.rsc";
use "rune:unix";
use "std:crypto";
use "std:fs";
use "std:io";
use "std:json";
use "std:path";
use "std:string";
use "std:time";

private string text(json.Value row, string key) {
    return json.asString(json.get(row, key));
}

private bool active(string status) {
    return status == "running" || status == "paused" || status == "created";
}

private struct Snapshot {
    string id;
    metrics.Sample sample;
    Array<json.Value> history;
}

public class Manager {
    private string directory;
    private string boot;
    private string parent;
    private string executable;
    private uint32 uid;
    private bool reconciled = false;
    private string runtime;
    private unix.Root root;
    private Array<metadata.Record> entries;
    private json.Value live = json.fromObject([], []);
    private Array<Snapshot> samples = [];
    private int64 bootOrigin;
    private int64 nextPoll = 0;
    private int64 nextSample = 0;

    public Manager(string directory, unix.Root root, uint32 uid) {
        this.directory = directory;
        this.uid = uid;
        this.root = root;
        this.boot = metadata.bootID();
        float64 uptime = (float64)string.fields(fs.readFile("/proc/uptime"))[0];
        this.bootOrigin = time.nowMilliSec() - (int64)(uptime * 1000.0);
        this.parent = metrics.cgroupParent();
        this.executable = config.defaults().runtimeExecutable;
        for each (string subdir in ["incoming", "bundles", "containers", "runtime"]) {
            privatePaths.checkChild(root, directory, subdir, uid, true);
        }
        this.runtime = privatePaths.directory(metadata.runtimeRoot(directory, this.boot), uid, true);
        this.entries = metadata.load(root, directory);
    }

    private void save(int index, metadata.Record entry) {
        metadata.save(this.root, this.directory, entry);
        this.entries[index] = entry;
    }

    private int index(string selector) {
        for (int i = 0; i < this.entries.length; i++) {
            if (this.entries[i].id == selector || this.entries[i].name == selector) {
                return i;
            }
        }
        throw new Error("managed container " + selector + " does not exist");
    }

    private json.Value state(metadata.Record entry) {
        if (entry.boot == this.boot && entry.runtimeId != "" && json.has(this.live, entry.runtimeId)) {
            json.Value row = json.get(this.live, entry.runtimeId);
            if (text(row, "bundle") != metadata.bundle(this.directory, entry.id)) {
                throw new Error("OCI bundle mismatch for " + entry.id);
            }
            return row;
        }
        return json.nullValue();
    }

    private void refreshRuntime() {
        Array<json.Value> rows = json.items(json.parse(crun.managedList(this.executable, this.runtime)));
        Array<string> ids = [];
        for each (json.Value row in rows) {
            ids.push(text(row, "id"));
        }
        this.live = json.fromObject(ids, rows);
    }

    // When recovering a create interrupted before its monitor acquired the
    // lock, revoke the pending marker before accepting an absent OCI ID.
    private bool settleCreate(metadata.Record entry) {
        string directory = metadata.attempt(this.directory, entry);
        if (!fs.isDir(directory)) {
            return true;
        }
        unix.Root attempt = unix.openRoot(directory);
        try {
            unix.File gate = unix.openLock(attempt, "create.lock", 384);
            try {
                if (!unix.tryLock(gate, true)) {
                    return false;
                }
                string marker = path.join(directory, "pending");
                if (fs.exists(marker)) {
                    unix.remove(attempt, "pending");
                }
                return true;
            } finally {
                unix.close(gate);
            }
        } finally {
            unix.close(attempt);
        }
    }

    private string createError(metadata.Record entry) {
        string directory = metadata.attempt(this.directory, entry);
        for each (string name in ["runtime-error", "create-failed"]) {
            string filename = path.join(directory, name);
            if (fs.isFile(filename)) {
                string detail = string.trimSpace(fs.readFile(filename));
                if (detail != "") {
                    return detail;
                }
            }
        }
        return "OCI creation did not complete. Start the container to retry or remove it.";
    }

    private bool reconcile(int index) {
        metadata.Record entry = this.entries[index];
        json.Value status = this.state(entry);
        string actual = "";
        if (json.kind(status) == "object") {
            actual = text(status, "status");
        }
        if (entry.status == "removing") {
            if (actual != "running" && actual != "paused") {
                this.removeFiles(index, entry);
                return true;
            }
            entry.status = actual;
            this.save(index, entry);
        }
        if (entry.status == "creating") {
            if (!this.settleCreate(entry)) {
                return false;
            }
            // OCI state may have appeared after the snapshot, before we
            // acquired the generation gate. Read it again under this lease.
            this.refreshRuntime();
            status = this.state(entry);
            if (json.kind(status) == "object") {
                actual = text(status, "status");
            } else {
                actual = "";
            }
        }
        string observed = entry.status;
        if (actual != "") {
            observed = actual;
        } else if (entry.status == "creating" || entry.status == "preparing") {
            observed = "failed";
            entry.error = this.createError(entry);
        } else if (active(entry.status)) {
            observed = "stopped";
        }
        int previousExit = entry.exitCode;
        if (observed == "stopped" && entry.runtimeId != "" && entry.exitCode < 0) {
            string receipt = path.join(metadata.attempt(this.directory, entry), "exit.json");
            if (fs.isFile(receipt)) {
                json.Value result = json.parse(fs.readFile(receipt));
                entry.exitCode = json.asInt(json.get(result, "exitCode"));
                entry.exitSignal = json.asInt(json.get(result, "exitSignal"));
            }
        }
        if (entry.status != observed || entry.exitCode != previousExit) {
            entry.status = observed;
            this.save(index, entry);
        }
        if (actual == "stopped") {
            this.deleteRuntime(entry);
        }
        return false;
    }

    private void reconcileExisting(int index) {
        if (this.reconcile(index)) {
            throw new Error("container was removed");
        }
    }

    private bool checkRuntime() {
        if (!this.reconciled || json.length(this.live) > 0) {
            return true;
        }
        for each (metadata.Record entry in this.entries) {
            if (active(entry.status) || entry.status == "creating" || entry.status == "removing") {
                return true;
            }
        }
        return false;
    }

    private void reconcileAll() {
        if (this.checkRuntime()) {
            this.refreshRuntime();
            this.reconciled = true;
        }
        for (int i = 0; i < this.entries.length;) {
            try {
                if (this.reconcile(i)) {
                    continue;
                }
            } catch (Error error) {
                io.error("ark supervisor: " + this.entries[i].id + ": " + error.message);
            }
            i++;
        }
    }

    public void poll() {
        int64 now = time.nowMilliSec();
        if (now < this.nextPoll) {
            return;
        }
        if (this.entries.length == 0) {
            this.nextPoll = now + 1000;
            return;
        }
        this.reconcileAll();
        this.nextPoll = now + 1000;
        if (now < this.nextSample) {
            return;
        }
        this.nextSample = now + 1000;
        Array<Snapshot> next = [];
        for each (metadata.Record entry in this.entries) {
            json.Value row = this.state(entry);
            Snapshot snapshot = this.snapshotFor(entry.runtimeId);
            if (entry.status == "running" && entry.cgroup != "" && json.kind(row) == "object") {
                snapshot.sample = metrics.sample(entry.cgroup, json.asInt(json.get(row, "pid")), snapshot.sample);
                if (json.asBool(json.get(snapshot.sample.data, "available"))) {
                    json.Value cpu = json.get(snapshot.sample.data, "cpuPercent");
                    if (!json.isNull(cpu)) {
                        if (snapshot.history.length == 30) {
                            snapshot.history = snapshot.history.slice(1, 30);
                        }
                        snapshot.history.push(json.fromObject(["atMs", "percent"],
                            [json.get(snapshot.sample.data, "sampledAtMs"), cpu]));
                    }
                }
                next.push(snapshot);
            } else if (snapshot.history.length > 0) {
                next.push(snapshot);
            }
        }
        this.samples = next;
    }

    private Snapshot snapshotFor(string id) {
        for each (Snapshot snapshot in this.samples) {
            if (snapshot.id == id) {
                return snapshot;
            }
        }
        return Snapshot{id: id, sample: metrics.unavailable("Waiting for the next resource sample."), history: []};
    }

    private json.Value view(metadata.Record entry, bool details) {
        json.Value record = metadata.encode(entry, this.directory);
        Array<string> keys = json.keys(record);
        Array<json.Value> values = [];
        for each (string key in keys) {
            values.push(json.get(record, key));
        }
        json.Value runtimeState = this.state(entry);
        int pid = 0;
        json.Value uptime = json.nullValue();
        if (json.kind(runtimeState) == "object") {
            pid = json.asInt(json.get(runtimeState, "pid"));
            int64 elapsed = time.nowMilliSec() - this.bootOrigin - entry.startedBootMs;
            if (entry.startedBootMs > 0 && elapsed >= 0 && (entry.status == "running" || entry.status == "paused")) {
                uptime = json.fromInt64(elapsed);
            }
        }
        Snapshot snapshot = this.snapshotFor(entry.runtimeId);
        metrics.Sample sample = metrics.unavailable("Container is not running.");
        if (entry.status == "running") {
            sample = metrics.unavailable("Waiting for the next resource sample.");
            if (entry.cgroup == "") {
                sample = metrics.unavailable("No delegated cgroup configured for this container.");
            } else {
                sample = snapshot.sample;
            }
        }
        keys.push("pid");
        values.push(json.fromInt(pid));
        keys.push("uptimeMs");
        values.push(uptime);
        keys.push("metrics");
        values.push(sample.data);
        if (details) {
            keys.push("runtime");
            values.push(runtimeState);
            keys.push("cpuHistory");
            values.push(json.fromArray(snapshot.history));
        }
        return json.fromObject(keys, values);
    }

    public json.Value list(string project) {
        this.poll();
        Array<json.Value> rows = [];
        for each (metadata.Record entry in this.entries) {
            if (project == "" || project == entry.project) {
                rows.push(this.view(entry, false));
            }
        }
        return json.fromArray(rows);
    }

    public json.Value inspect(string selector) {
        this.poll();
        return this.view(this.entries[this.index(selector)], true);
    }

    private string cgroup(string id) {
        if (this.parent == "") {
            return "";
        }
        return this.parent + "/" + id;
    }

    private workload.Prepared readWorkload(string bundle) {
        return workload.decode(json.parse(fs.readFile(path.join(bundle, "workload.json"))));
    }

    private void newGeneration(int index) {
        metadata.Record entry = this.entries[index];
        string oldAttempt = "";
        if (entry.runtimeId != "") {
            oldAttempt = metadata.attempt(this.directory, entry);
        }
        this.deleteRuntime(entry);
        entry.runtimeId = "ark-" + crypto.randomText();
        entry.boot = this.boot;
        entry.cgroup = this.cgroup(entry.runtimeId);
        entry.exitCode = -1;
        entry.exitSignal = -1;
        entry.startedAt = 0;
        entry.startedBootMs = 0;
        entry.status = "creating";
        entry.error = "";
        this.save(index, entry);

        string bundle = metadata.bundle(this.directory, entry.id);
        string directory = metadata.attempt(this.directory, entry);
        try {
            workload.Prepared prepared = this.readWorkload(bundle);
            oci.configureManaged(bundle, prepared.process, prepared.annotations, entry.cgroup);
            fs.mkdirAll(directory);
            fs.writeFile(path.join(directory, "pending"), "");
            fs.writeFile(path.join(directory, "create.lock"), "");
            crun.launchMonitor(this.executable, this.runtime, entry.cgroup,
                oci.Bundle{directory: bundle, id: entry.runtimeId}, directory);
            int64 deadline = time.nowMilliSec() + 8000;
            while (true) {
                bool ready = fs.exists(path.join(directory, "created")) || fs.exists(path.join(directory, "create-failed"));
                if (ready && this.settleCreate(entry)) {
                    break;
                }
                if (time.nowMilliSec() >= deadline) {
                    // Leave the generation recoverable while the monitor still holds its gate.
                    throw new Error("OCI creation is still pending for " + entry.id + "; inspect before retrying");
                }
                time.sleep(20);
            }
        } finally {
            if (oldAttempt != "" && fs.isDir(oldAttempt)) {
                workspace.remove(oldAttempt);
            }
            this.refreshRuntime();
            this.reconcileExisting(index);
        }
        entry = this.entries[index];
        if (entry.status != "created") {
            throw new Error("could not create " + entry.id + ": " + entry.error);
        }
    }

    public string create(string token, string requestedName, bool start) {
        string name = requestedName;
        if (!metadata.validID(token)) {
            throw new ArgumentError("invalid staged workload ID");
        }
        string relative = "incoming/" + token;
        privatePaths.checkChild(this.root, this.directory, relative, this.uid, false);
        string staging = path.join(this.directory, relative);
        workload.Prepared prepared = this.readWorkload(staging);
        string id = "ark-" + crypto.randomText();
        if (name == "") {
            name = id;
            if (prepared.annotations.service != "") {
                name = prepared.annotations.project + "-" + prepared.annotations.service + "-" + string.trimPrefix(id, "ark-");
                if (!metadata.validName(name)) {
                    name = id;
                }
            }
        }
        if (!metadata.validName(name) || metadata.validID(name) && name != id) {
            throw new ArgumentError("use a name of 1–100 letters, digits, dots, underscores or hyphens");
        }
        for each (metadata.Record existing in this.entries) {
            if (existing.name == name) {
                throw new Error("container name " + name + " is already in use");
            }
        }
        metadata.Record entry = metadata.Record{id: id, name: name, project: prepared.annotations.project,
            service: prepared.annotations.service, image: prepared.annotations.image, digest: prepared.annotations.digest,
            boot: this.boot, runtimeId: "", status: "preparing", cgroup: "", error: "",
            createdAt: time.nowMilliSec(), startedAt: 0, startedBootMs: 0, exitCode: -1, exitSignal: -1};
        metadata.save(this.root, this.directory, entry);
        int index = this.entries.length;
        this.entries.push(entry);
        unix.rename(this.root, relative, "bundles/" + id);
        unix.syncDir(this.root, "incoming");
        unix.syncDir(this.root, "bundles");
        this.newGeneration(index);
        if (start) {
            this.start(index);
        }
        return id;
    }

    private void start(int index) {
        metadata.Record entry = this.entries[index];
        if (entry.status == "stopped" || entry.status == "failed") {
            this.newGeneration(index);
            entry = this.entries[index];
        }
        if (entry.status != "created") {
            throw new Error("container must be created or stopped to start; current state is " + entry.status);
        }
        entry.startedAt = time.nowMilliSec();
        entry.startedBootMs = entry.startedAt - this.bootOrigin;
        this.save(index, entry);
        crun.lifecycle(this.executable, this.runtime, entry.cgroup, metadata.attempt(this.directory, entry), "start", entry.runtimeId, "");
        this.refreshRuntime();
        this.reconcileExisting(index);
    }

    private void deleteRuntime(metadata.Record entry) {
        if (entry.runtimeId == "") {
            return;
        }
        string state = path.join(metadata.runtimeRoot(this.directory, entry.boot), entry.runtimeId);
        if (entry.boot == this.boot) {
            if (json.kind(this.state(entry)) == "object" || fs.isDir(state)) {
                crun.lifecycle(this.executable, this.runtime, entry.cgroup,
                    metadata.attempt(this.directory, entry), "delete", entry.runtimeId, "");
                this.refreshRuntime();
            }
        } else if (fs.isDir(state)) {
            // A previous boot's PID namespace and cgroup no longer exist.
            workspace.remove(state);
        }
    }

    private void removeFiles(int index, metadata.Record entry) {
        this.deleteRuntime(entry);
        string directory = metadata.bundle(this.directory, entry.id);
        if (fs.isDir(directory)) {
            workspace.remove(directory);
        }
        metadata.erase(this.root, entry.id);
        Array<metadata.Record> retained = [];
        for (int i = 0; i < this.entries.length; i++) {
            if (index != i) {
                retained.push(this.entries[i]);
            }
        }
        this.entries = retained;
    }

    public json.Value action(string operation, string selector) {
        this.refreshRuntime();
        int index = this.index(selector);
        if (this.reconcile(index)) {
            throw new Error("container " + selector + " was removed");
        }
        metadata.Record entry = this.entries[index];
        if (operation == "start" || operation == "restart") {
            if (operation == "restart" && (entry.status == "running" || entry.status == "paused")) {
                crun.lifecycle(this.executable, this.runtime, entry.cgroup, metadata.attempt(this.directory, entry), "kill", entry.runtimeId, "TERM");
                int64 deadline = time.nowMilliSec() + 10000;
                while (this.entries[index].status != "stopped") {
                    if (time.nowMilliSec() >= deadline) {
                        throw new Error("container did not stop within 10 seconds; use ark kill before restarting");
                    }
                    time.sleep(100);
                    this.refreshRuntime();
                    this.reconcileExisting(index);
                }
            }
            this.start(index);
        } else if (operation == "stop" || operation == "kill") {
            if (entry.status != "running" && entry.status != "paused") {
                throw new Error("container " + entry.id + " is " + entry.status);
            }
            string signal = "TERM";
            if (operation == "kill") {
                signal = "KILL";
            }
            crun.lifecycle(this.executable, this.runtime, entry.cgroup, metadata.attempt(this.directory, entry), "kill", entry.runtimeId, signal);
        } else if (operation == "rm") {
            if (entry.status != "stopped" && entry.status != "failed" && entry.status != "created") {
                throw new Error("stop or kill " + entry.id + " before removal");
            }
            entry.status = "removing";
            this.save(index, entry);
            this.removeFiles(index, entry);
        } else {
            throw new ArgumentError("unsupported lifecycle operation");
        }
        this.nextPoll = 0;
        return json.fromObject(["id", "runtimeId"], [json.fromString(entry.id), json.fromString(entry.runtimeId)]);
    }
}
