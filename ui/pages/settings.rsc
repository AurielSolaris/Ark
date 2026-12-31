package settingsPage;

use "./config/settings.rsc";
use "./ui/components.rsc";
use "./ui/theme.rsc";
use "rune:ui";
use "std:fs";
use "std:json";
use "std:path";
use "std:process";
use "std:string";

private string storageRoot(string suffix) {
    string base = process.env("XDG_DATA_HOME");
    if (!string.hasPrefix(base, "/")) {
        base = path.join(process.env("HOME"), ".local/share");
    }
    return path.join(base, "ark/" + suffix);
}

public ui.Node view(theme.Palette colors, components.Controls controls, string endpoint, bool online,
    bool dark, Array<json.Value> records, void() lightMode, void() darkMode) {
    string status = "Unreachable";
    if (online) { status = "Connected"; }
    int delegated = 0;
    for each (json.Value record in records) {
        if (components.field(record, "cgroup") != "") { delegated++; }
    }
    string availability = "cgroup v2 is unavailable.";
    if (fs.isFile("/sys/fs/cgroup/cgroup.controllers")) {
        availability = "cgroup v2 is present. " + (string)delegated + " listed containers have a recorded cgroup path.";
    }
    string configured = process.env("ARK_CGROUP_PARENT");
    if (configured == "") { configured = "Unset in this desktop process"; }
    string lightRole = "active";
    string darkRole = "";
    if (dark) { lightRole = ""; darkRole = "active"; }
    return components.column([components.title(colors, "Settings"),
        components.panel(colors, [components.section(colors, "Appearance"),
            components.row([controls.button(colors, "light", "Light", 90, lightRole, lightMode),
                controls.button(colors, "dark", "Dark", 90, darkRole, darkMode)], 42, 8)]),
        components.panel(colors, [components.section(colors, "Supervisor and runtime"),
            components.detail(colors, status + "   " + endpoint),
            components.detail(colors, "Default OCI runtime   " + config.defaults().runtimeExecutable),
            components.detail(colors, availability),
            components.detail(colors, "Desktop ARK_CGROUP_PARENT   " + configured)]),
        components.panel(colors, [components.section(colors, "Local storage"),
            components.detail(colors, "OCI cache   " + storageRoot("images/v1")),
            components.detail(colors, "Supervisor data   " + storageRoot("supervisor-v1"))])], 12);
}
