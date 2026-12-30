package composeWindow;

use "./modules/compose/client.rsc";
use "./ui/glass.rsc";
use "rune:ui";
use "rune:ui/desktop";
use "std:string";

private class Inspection {
    private string filename;
    private compose.Project project;
    private string title;
    private string detail;
    private int first;

    public Inspection(string filename) {
        this.filename = filename;
        this.reload();
    }

    public void reload() {
        this.first = 0;
        try {
            this.project = compose.load(this.filename);
            this.title = this.project.name;
            int count = this.project.services.length;
            this.detail = (string) count + " services";
            if (count == 1) {
                this.detail = "1 service";
            }
        } catch (Error error) {
            this.project = compose.Project{name: "", services: []};
            this.title = "Could not load project";
            this.detail = string.replaceAll(error.message, "\n", " ");
        }
    }

    public bool scroll(int step) {
        int next = ui.scrollIndex(this.first, step, this.project.services.length, 5);
        if (next == this.first) {
            return false;
        }
        this.first = next;
        return true;
    }

    public ui.Node serviceRow(int index) {
        compose.Service service = this.project.services[index];
        string source = service.image;
        if (source == "") {
            source = "Build from source";
        } else if (service.build) {
            source = source + " + build";
        }
        string name = service.name;
        template {
            <Row css="
                Row { width: 100%; height: 31px; padding: 5px; gap: 18px; align-items: center;
                      background: #f8fcffbf; border-radius: 7px; overflow: hidden; }
                .service { width: 190px; color: #14294a; font-size: 13px; }
                .source { color: #294566; font-family: monospace; font-size: 12px; }
            ">
                <Text class="service">{{ name }}</Text>
                <Text class="source">{{ source }}</Text>
            </Row>
        }
    }

    public ui.Node content() {
        template {
            <Column css="
                Column { width: 100%; height: 100%; gap: 8px; overflow: hidden; font-family: sans-serif; }
                .project { width: 100%; height: 37px; color: #14294a; font-size: 29px; }
                .detail { width: 100%; height: 25px; color: #294566; font-size: 14px; }
                .services { width: 100%; height: 180px; gap: 5px; }
            ">
                <Text class="project">{{ this.title }}</Text>
                <Text class="detail">{{ this.detail }}</Text>
                <LazyColumn class="services" count={{ this.project.services.length }} first={{ this.first }}
                    visible={{ 5 }} item={{ this.serviceRow }} />
            </Column>
        }
    }
}

private ui.Node window(string filename, void() reload) {
    template {
        <Column css="
            .window { width: 100%; height: 100%; padding: 28px; gap: 19px; font-family: sans-serif; }
            .toolbar { width: 100%; height: 44px; align-items: center; }
            .title { flex-grow: 1; color: #f2f6ff; font-size: 32px; }
            .action { width: 116px; height: 44px; }
            .target { width: 100%; height: 100%; background: transparent; color: transparent; }
            .caption { width: 100%; height: 100%; justify-content: center; align-items: center; }
            .caption Text { color: #142e59; font-size: 14px; }
            .card { width: 100%; height: 322px; padding: 22px; gap: 10px; overflow: hidden; }
            .file { width: 100%; height: 22px; color: #334f77; font-family: monospace; font-size: 12px; }
            .projectArea { width: 100%; height: 246px; }
        " class="window">
            <Row class="toolbar">
                <Text class="title">Compose</Text>
                <Box class="action">
                    <Button class="target" onClick={{ reload }}>Reload</Button>
                    <Row class="caption"><Text>Reload</Text></Row>
                </Box>
            </Row>
            <Column class="card">
                <Text class="file">{{ filename }}</Text>
                <Box class="projectArea" />
            </Column>
        </Column>
    }
}

private Array<uint8> draw(Inspection inspection, ui.Bounds area, int width, Array<uint8> backing) {
    Array<uint8> frame = backing.slice(0, backing.length);
    glass.paint(inspection.content(), area, width, frame);
    return frame;
}

public void open(string filename) {
    int width = 820;
    int height = 442;
    Inspection inspection = new Inspection(filename);
    ui.Node root = window(filename, inspection.reload);
    ui.LayoutResult layout = ui.layout(root, width, height);
    if (layout.error != "") {
        throw new Error(layout.error);
    }
    // Preorder bounds for the reload button, frosted card, and project area.
    ui.Bounds area = layout.bounds[9];
    Array<uint8> backing = glass.surface(width, height, layout.bounds[3], layout.bounds[7]);
    glass.paint(root, layout.bounds[0], width, backing);
    Array<uint8> frame = draw(inspection, area, width, backing);
    try {
        while (true) {
            ui.InputEvent event = ui.inputEvent(desktop.frame("Ark Compose", width, height, frame));
            if (event.kind == "close") {
                break;
            }
            if (event.kind == "enter") {
                inspection.reload();
            } else if (event.kind == "click") {
                if (!ui.activate(ui.controlAt(root, width, height, event.x, event.y))) {
                    continue;
                }
            } else if (event.kind == "scroll") {
                if (event.x < area.x || event.x >= area.x + area.width ||
                    event.y < area.y || event.y >= area.y + area.height ||
                    !inspection.scroll(event.step)) {
                    continue;
                }
            } else {
                continue;
            }
            frame = draw(inspection, area, width, backing);
        }
    } finally {
        desktop.close();
    }
}
