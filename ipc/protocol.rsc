package protocol;

use "std:json";
use "std:string";

public string ping() {
    return "ARK/1 PING";
}

public string pong() {
    return "ARK/1 PONG";
}

public string unsupportedRequest() {
    return "ARK/1 ERROR unsupported-request";
}

public string encodeRequest(string action, string target, string name) {
    return "ARK/1 REQUEST " + json.stringify(json.fromObject(["action", "target", "name"],
        [json.fromString(action), json.fromString(target), json.fromString(name)]));
}

public json.Value decodeRequest(string message) {
    if (!string.hasPrefix(message, "ARK/1 REQUEST ")) {
        throw new Error("unsupported request");
    }
    return json.parse(string.trimPrefix(message, "ARK/1 REQUEST "));
}

public string reply(json.Value value) {
    return "ARK/1 OK " + json.stringify(value);
}

public string failure(string message) {
    return "ARK/1 ERROR " + json.stringify(json.fromString(message));
}

public json.Value result(string frame) {
    if (string.hasPrefix(frame, "ARK/1 OK ")) {
        return json.parse(string.trimPrefix(frame, "ARK/1 OK "));
    }
    if (frame == unsupportedRequest()) {
        throw new Error("unsupported lifecycle request; verify that the supervisor was started with this Ark version");
    }
    if (string.hasPrefix(frame, "ARK/1 ERROR ")) {
        throw new Error(json.asString(json.parse(string.trimPrefix(frame, "ARK/1 ERROR "))));
    }
    throw new Error("unexpected control response");
}
