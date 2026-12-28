package dashboard;

use "rune:ui";

private ui.Node statusDot(ui.Color accent) {
    ui.Node dot = ui.box(ui.options(ui.fixed(12), ui.fixed(12)));
    return ui.rounded(ui.background(dot, accent), 6);
}

public struct Regions {
    ui.Bounds refresh;
    ui.Bounds panel;
    ui.Bounds status;
}

public Regions regions(ui.Node root, int width, int height) {
    ui.LayoutResult layout = ui.layout(root, width, height);
    if (layout.error != "") {
        throw new Error(layout.error);
    }
    // Preorder slots for the Refresh capsule, panel, and reserved status area.
    return Regions{refresh: layout.bounds[3], panel: layout.bounds[7], status: layout.bounds[10]};
}

public ui.Node statusView(string status, string detail, ui.Color accent) {
    template {
        <Column css="
            Column.state { width: 100%; height: 100%; gap: 7px; font-family: sans-serif; }
            .status { width: 100%; height: 43px; gap: 11px; align-items: center; }
            .statusText { color: #14294a; font-size: 33px; }
            .detail { width: 100%; height: 22px; color: #294566; font-size: 14px; }
        " class="state">
            <Row class="status">
                {{ statusDot(accent) }}
                <Text class="statusText">{{ status }}</Text>
            </Row>
            <Text class="detail">{{ detail }}</Text>
        </Column>
    }
}

public ui.Node view(string endpoint, void() refresh) {
    template {
        <Column css="
            Column.app { width: 100%; height: 100%; padding: 28px; gap: 19px; font-family: sans-serif; }
            .toolbar { width: 100%; height: 44px; align-items: center; }
            .title { flex-grow: 1; color: #f2f6ff; font-size: 32px; }
            .refresh { width: 116px; height: 44px; }
            .hitTarget { width: 100%; height: 100%; background: transparent; color: transparent; }
            .caption { width: 100%; height: 100%; justify-content: center; align-items: center; }
            .caption Text { color: #142e59; font-size: 14px; }
            .rim { width: 100%; height: 193px; padding: 1px; }
            .panel { width: 100%; height: 100%; padding: 21px; gap: 7px;
                     overflow: hidden; }
            .heading { height: 20px; color: #334f77; font-size: 14px; }
            .state { width: 100%; height: 72px; }
            .rule { width: 100%; height: 1px; background: #2f548b42; }
            .endpoint { width: 100%; height: 34px; gap: 19px; align-items: center; overflow: hidden; }
            .label { width: 82px; color: #334f77; font-size: 13px; }
            .path { color: #193a61; font-size: 11px; font-family: monospace; }
        " class="app">
            <Row class="toolbar">
                <Text class="title">Ark</Text>
                <Box class="refresh">
                    <Button class="hitTarget" onClick={{ refresh }}>Refresh</Button>
                    <Row class="caption"><Text>Refresh</Text></Row>
                </Box>
            </Row>
            <Box class="rim">
                <Column class="panel">
                    <Text class="heading">Control server</Text>
                    <Box class="state" />
                    <Box class="rule" />
                    <Row class="endpoint">
                        <Text class="label">Unix socket</Text>
                        <Text class="path">{{ endpoint }}</Text>
                    </Row>
                </Column>
            </Box>
        </Column>
    }
}
