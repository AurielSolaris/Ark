package protocol;

public string ping() {
    return "ARK/1 PING";
}

public string pong() {
    return "ARK/1 PONG";
}

public string unsupportedRequest() {
    return "ARK/1 ERROR unsupported-request";
}
