package dashboard;

use "rune:ui";

private ui.Node statusDot(ui.Color accent) {
    ui.Node dot = ui.box(ui.options(ui.fixed(10), ui.fixed(10)));
    return ui.rounded(ui.background(dot, accent), 5);
}

public ui.Node view(string endpoint, string status, string detail, ui.Color accent, void() refresh) {
    template {
        <Column css="
            Column.app { width: 100%; height: 100%; padding: 24px; gap: 16px; font-family: sans-serif; }
            .title { height: 40px; color: #ecf8f3; font-size: 32px; }
            .panel { width: 100%; height: 208px; padding: 18px; gap: 10px;
                     background: #19252d; border-radius: 14px; overflow: hidden; }
            .toolbar { width: 100%; height: 36px; gap: 16px; align-items: center; }
            .heading { flex-grow: 1; color: #d9e7e9; font-size: 17px; }
            .refresh { width: 100px; height: 36px; padding: 9px; background: #8be1bf;
                       border-radius: 8px; color: #122820; font-size: 13px; }
            .status { width: 100%; height: 25px; gap: 8px; align-items: center; }
            .statusText { color: #f1f7f5; font-size: 19px; }
            .detail { width: 100%; height: 20px; color: #a7bbc4; font-size: 13px; }
            .endpoint { width: 100%; height: 60px; padding: 9px; gap: 3px;
                        background: #10191f; border-radius: 8px; overflow: hidden; }
            .label { color: #a7bbc4; font-size: 11px; }
            .path { color: #e0edf0; font-size: 11px; font-family: monospace; }
        " class="app">
            <Text class="title">Ark</Text>
            <Column class="panel">
                <Row class="toolbar">
                    <Text class="heading">Control server</Text>
                    <Button class="refresh" onClick={{ refresh }}>Refresh</Button>
                </Row>
                <Row class="status">
                    {{ statusDot(accent) }}
                    <Text class="statusText">{{ status }}</Text>
                </Row>
                <Text class="detail">{{ detail }}</Text>
                <Column class="endpoint">
                    <Text class="label">Unix socket</Text>
                    <Text class="path">{{ endpoint }}</Text>
                </Column>
            </Column>
        </Column>
    }
}
