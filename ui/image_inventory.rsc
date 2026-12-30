package inventory;

use "./modules/compose/client.rsc";
use "./ui/inventory_view.rsc";
use "rune:ui";
use "std:string";

public class Images {
    private Array<compose.ImageEntry> entries = [];
    private string detail = "";
    private int first = 0;

    public void reload() {
        this.first = 0;
        try {
            this.entries = compose.images();
            int count = this.entries.length;
            if (count == 0) {
                this.detail = "Run a Compose service to cache its image here.";
            } else if (count == 1) {
                this.detail = "1 cached reference";
            } else {
                this.detail = (string) count + " cached references";
            }
        } catch (Error error) {
            this.entries = [];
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
        compose.ImageEntry entry = this.entries[index];
        return inventoryView.row(entry.reference, entry.digest, entry.platform);
    }

    public ui.Node view() {
        return inventoryView.list("Images", this.detail, this.entries.length, this.first, this.row);
    }
}
