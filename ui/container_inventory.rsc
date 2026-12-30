package containerInventory;

use "./ipc/workloads.rsc";
use "./ui/container_details.rsc";
use "./ui/inventory_view.rsc";
use "rune:ui";
use "std:json";
use "std:string";

private string text(json.Value row, string key) {
    return json.asString(json.get(row, key));
}

public class Overview {
    private workloads.Session session;
    private Array<json.Value> entries = [];
    private json.Value selected = json.nullValue();
    private string selectedID = "";
    private string detail = "";
    private int first = 0;

    public Overview(string endpoint, uint32 uid) {
        this.session = new workloads.Session(endpoint, uid);
    }

    public void openList() {
        this.selectedID = "";
        this.selected = json.nullValue();
        this.reload();
    }

    public void reload() {
        try {
            if (this.selectedID != "") {
                this.selected = this.session.inspect(this.selectedID, false);
                this.detail = "";
                return;
            }
            this.entries = this.session.all();
            if (this.first >= this.entries.length) {
                this.first = 0;
            }
            this.detail = "";
            if (this.entries.length == 0) {
                this.detail = "No containers. Start the supervisor and run an image or Compose service.";
            }
        } catch (Error error) {
            this.selected = json.nullValue();
            this.selectedID = "";
            this.entries = [];
            this.detail = string.replaceAll(error.message, "\n", " ");
        }
    }

    public void perform(string operation, string id) {
        if (operation == "inspect") {
            this.selectedID = id;
            this.reload();
            return;
        }
        if (operation == "back") {
            this.openList();
            return;
        }
        try {
            string changed = this.session.action(operation, id, true, false);
            if (operation == "rm") {
                this.openList();
                this.detail = "Removed " + changed + ".";
            } else {
                this.reload();
                this.detail = changed + " · " + operation + " accepted.";
            }
        } catch (Error error) {
            this.detail = string.replaceAll(error.message, "\n", " ");
        }
    }

    public bool scroll(int step) {
        if (this.selectedID != "") {
            return false;
        }
        int next = ui.scrollIndex(this.first, step, this.entries.length, inventoryView.visibleRows());
        if (next == this.first) {
            return false;
        }
        this.first = next;
        return true;
    }

    public ui.Node row(int index) {
        json.Value entry = this.entries[index];
        string id = text(entry, "id");
        string name = id;
        string identity = text(entry, "image");
        if (json.has(entry, "name")) {
            name = text(entry, "name");
            identity = id + "  ·  " + identity;
            EntryAction inspect = new EntryAction(this, id, "inspect", "Inspect");
            return inventoryView.rowWithAction(name, identity, containerDetails.overview(entry), inspect.button());
        }
        if (text(entry, "service") != "") {
            name = text(entry, "project") + "/" + text(entry, "service");
        }
        string status = text(entry, "status") + " · Foreground";
        if (text(entry, "status") == "running") {
            EntryAction stop = new EntryAction(this, id, "stop", "Stop");
            return inventoryView.rowWithAction(name, identity, status, stop.button());
        }
        return inventoryView.row(name, identity, status);
    }

    private ui.Node actions(string id, string state) {
        EntryAction back = new EntryAction(this, id, "back", "Back");
        EntryAction start = new EntryAction(this, id, "start", "Start");
        EntryAction stop = new EntryAction(this, id, "stop", "Stop");
        EntryAction restart = new EntryAction(this, id, "restart", "Restart");
        EntryAction remove = new EntryAction(this, id, "rm", "Remove");
        ui.Node left = ui.box(ui.options(ui.fixed(0), ui.fixed(0)));
        ui.Node right = left;
        if (state == "running" || state == "paused") {
            left = stop.button();
            right = restart.button();
        } else if (state == "created" || state == "stopped" || state == "failed") {
            left = start.button();
            right = remove.button();
        }
        template {
            <Row css="Row { width: 100%; height: 35px; gap: 8px; align-items: center; }">
                {{ back.button() }}
                {{ left }}
                {{ right }}
            </Row>
        }
    }

    public ui.Node view() {
        if (!json.isNull(this.selected)) {
            return containerDetails.view(this.selected, this.detail, this.actions(this.selectedID, text(this.selected, "status")));
        }
        return inventoryView.list("Containers", this.detail, this.entries.length, this.first, this.row);
    }
}

private class EntryAction {
    private Overview overview;
    private string id;
    private string operation;
    private string label;

    public EntryAction(Overview overview, string id, string operation, string label) {
        this.overview = overview;
        this.id = id;
        this.operation = operation;
        this.label = label;
    }

    public void click() {
        this.overview.perform(this.operation, this.id);
    }

    public ui.Node button() {
        template {
            <Box css="
                Box.action { width: 72px; height: 30px; background: #e3ebf9; border-radius: 8px; }
                .target { width: 100%; height: 100%; background: transparent; color: transparent; }
                .caption { width: 100%; height: 100%; justify-content: center; align-items: center; }
                .caption Text { color: #193a61; font-size: 12px; }
            " class="action">
                <Button class="target" onClick={{ this.click }}>{{ this.label }}</Button>
                <Row class="caption"><Text>{{ this.label }}</Text></Row>
            </Box>
        }
    }
}
