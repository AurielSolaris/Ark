package workloads;

use "./cli/control_options.rsc";
use "./core/workspace.rsc";
use "./host/identity.rsc";
use "./ipc/client.rsc";
use "./modules/compose/client.rsc";
use "./modules/runtime/containers.rsc";
use "./supervisor/store.rsc";
use "std:fs";
use "std:json";
use "std:path";
use "std:time";

public class Session {
    private string endpoint;
    private uint32 uid;

    public Session(string endpoint, uint32 uid) {
        this.endpoint = endpoint;
        this.uid = uid;
    }

    public json.Value request(string action, string target) {
        if (this.endpoint == "") {
            throw new Error("set XDG_RUNTIME_DIR or ARK_SOCKET to reach the supervisor");
        }
        return client.call(this.endpoint, this.uid, action, target, "");
    }

    public Array<json.Value> list(string project) {
        return json.items(this.request("list", project));
    }

    public Array<json.Value> all() {
        Array<json.Value> rows = [];
        if (this.endpoint != "") {
            try {
                rows = this.list("");
            } catch (Error error) {
                if (!client.offline(error)) {
                    throw error;
                }
            }
        }
        try {
            for each (json.Value row in json.items(json.parse(containers.listJSON(this.uid)))) {
                rows.push(row);
            }
        } catch (Error error) {
            if (rows.length == 0 && this.endpoint == "") {
                throw error;
            }
        }
        return rows;
    }

    public json.Value inspect(string selector, bool legacy) {
        if (legacy && metadata.validID(selector)) {
            if (this.endpoint == "") {
                return json.parse(containers.inspectJSON(this.uid, selector));
            }
            try {
                return this.request("inspect", selector);
            } catch (Error error) {
                if (client.offline(error) || client.notManaged(error)) {
                    return json.parse(containers.inspectJSON(this.uid, selector));
                }
                throw error;
            }
        }
        return this.request("inspect", selector);
    }

    public string action(string operation, string selector, bool legacy, bool wait) {
        json.Value result;
        if (legacy && operation == "stop" && metadata.validID(selector)) {
            if (this.endpoint == "") {
                return this.foregroundStop(selector, wait);
            }
            try {
                result = this.request(operation, selector);
            } catch (Error error) {
                if (client.offline(error) || client.notManaged(error)) {
                    return this.foregroundStop(selector, wait);
                }
                throw error;
            }
        } else {
            result = this.request(operation, selector);
        }
        string id = json.asString(json.get(result, "id"));
        if (wait && (operation == "stop" || operation == "kill")) {
            this.waitStopped(id, json.asString(json.get(result, "runtimeId")));
        }
        return id;
    }

    private string foregroundStop(string selector, bool wait) {
        if (wait) {
            containers.stop(this.uid, selector);
            return selector;
        }
        return containers.requestStop(this.uid, selector);
    }

    private void waitStopped(string id, string generation) {
        int64 deadline = time.nowMilliSec() + 10000;
        while (time.nowMilliSec() < deadline) {
            try {
                json.Value state = this.request("inspect", id);
                if (json.asString(json.get(state, "status")) == "stopped" ||
                    json.asString(json.get(state, "runtimeId")) != generation) {
                    return;
                }
            } catch (Error error) {
                if (client.notManaged(error)) {
                    return;
                }
                throw error;
            }
            time.sleep(150);
        }
        throw new Error(id + " did not stop within 10 seconds. Use ark kill " + id + " to send SIGKILL.");
    }

    private string submit(string stage, string name, bool start) {
        string operation = "create";
        if (start) {
            operation = "run";
        }
        return json.asString(client.call(this.endpoint, this.uid, operation, path.basename(stage), name));
    }

    private string staging() {
        client.ping(this.endpoint, this.uid);
        return workspace.createIn(metadata.incoming(metadata.dataPath(this.uid), this.uid));
    }

    private void discard(string stage) {
        if (!fs.isDir(stage)) {
            return;
        }
        string discarded = path.join(path.dirname(stage), ".discard-" + path.basename(stage));
        try {
            fs.rename(stage, discarded);
        } catch (Error error) {
            if (fs.exists(stage)) {
                throw error;
            }
            // The supervisor adopted the stage before this client finished.
            return;
        }
        workspace.remove(discarded);
    }

    public string composeRun(string filename, string service) {
        string stage = this.staging();
        try {
            fs.writeFile(path.join(stage, "workload.json"), compose.prepareJSON(filename, service, stage));
            return this.submit(stage, "", true);
        } finally {
            this.discard(stage);
        }
    }

    public string image(string reference, Array<string> command, string name, bool start) {
        string stage = this.staging();
        try {
            fs.writeFile(path.join(stage, "workload.json"), compose.prepareImageJSON(reference, stage, command));
            return this.submit(stage, name, start);
        } finally {
            this.discard(stage);
        }
    }
}

public Session local(bool required) {
    string endpoint = "";
    try {
        endpoint = controlOptions.defaultSocket();
    } catch (ArgumentError error) {
        if (required) {
            throw error;
        }
    }
    return new Session(endpoint, identity.caller().uid);
}
