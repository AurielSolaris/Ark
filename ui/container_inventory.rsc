package containerInventory;

use "./modules/runtime/containers.rsc";
use "./ui/inventory_view.rsc";
use "rune:ui";
use "std:string";

public class Overview {
    private uint32 uid;
    private Array<containers.Container> entries = [];
    private string detail = "";
    private int first = 0;

    public Overview(uint32 uid) {
        this.uid = uid;
    }

    public void reload() {
        this.first = 0;
        try {
            this.entries = containers.list(this.uid);
            this.detail = "Resource metrics unavailable for foreground containers.";
            if (this.entries.length == 0) {
                this.detail = "No containers in this session. Start a foreground Compose service, then refresh.";
            }
        } catch (Error error) {
            this.entries = [];
            this.detail = string.replaceAll(error.message, "\n", " ");
        }
    }

    public void stop(string id) {
        try {
            string detail = containers.requestStop(this.uid, id);
            this.reload();
            this.detail = detail + " Refresh to check its state.";
        } catch (Error error) {
            this.reload();
            this.detail = string.replaceAll(error.message, "\n", " ");
        }
    }

    public bool scroll(int step) {
        int next = ui.scrollIndex(this.first, step, this.entries.length, inventoryView.visibleRows());
        if (next == this.first) {
            return false;
        }
        this.first = next;
        return true;
    }

    public ui.Node row(int index) {
        containers.Container entry = this.entries[index];
        string name = entry.id;
        if (entry.service != "") {
            name = entry.project + "/" + entry.service;
        }
        string status = entry.status;
        if (entry.pid > 0) {
            status = status + " " + (string) entry.pid;
        }
        if (entry.status == "running") {
            StopAction action = new StopAction(this, entry.id);
            return inventoryView.rowWithAction(name, entry.image, status, action.button());
        }
        return inventoryView.row(name, entry.image, status);
    }

    public ui.Node view() {
        return inventoryView.list("Containers", this.detail, this.entries.length, this.first, this.row);
    }
}


private class StopAction {
    private Overview overview;
    private string id;

    public StopAction(Overview overview, string id) {
        this.overview = overview;
        this.id = id;
    }

    public void click() {
        this.overview.stop(this.id);
    }

    public ui.Node button() {
        template {
            <Box css="
                Box.stop { width: 58px; height: 30px; background: #e3ebf9; border-radius: 8px; }
                .target { width: 100%; height: 100%; background: transparent; color: transparent; }
                .caption { width: 100%; height: 100%; justify-content: center; align-items: center; }
                .caption Text { color: #193a61; font-size: 12px; }
            " class="stop">
                <Button class="target" onClick={{ this.click }}>Stop</Button>
                <Row class="caption"><Text>Stop</Text></Row>
            </Box>
        }
    }
}
