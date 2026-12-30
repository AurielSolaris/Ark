package workload;

use "./core/oci_bundle.rsc";
use "std:json";

public struct Prepared {
    oci.Process process;
    oci.Annotations annotations;
}

private Array<string> strings(json.Value values) {
    Array<string> decoded = [];
    for each (json.Value value in json.items(values)) {
        decoded.push(json.asString(value));
    }
    return decoded;
}

public Prepared decode(json.Value result) {
    return Prepared{
        process: oci.Process{args: strings(json.get(result, "args")), env: strings(json.get(result, "env")),
            cwd: json.asString(json.get(result, "cwd"))},
        annotations: oci.Annotations{project: json.asString(json.get(result, "project")),
            service: json.asString(json.get(result, "service")), image: json.asString(json.get(result, "image")),
            digest: json.asString(json.get(result, "digest"))}};
}
