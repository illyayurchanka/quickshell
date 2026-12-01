import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common

// Widget cards placed on a grid from ~/.config/quickshell/widgets-layout.json, plus the
// layout editor (pencil button bottom-right, `qs ipc call dashboard edit`, Esc / Done
// to leave). Widgets come from DashRegistry. Every change is saved right away.
// Outside the editor, Esc returns the stage (DashStage.qml) to idle.
Item {
    id: root

    property bool editMode: false
    readonly property string layoutPath: Quickshell.shellDir + "/widgets-layout.json"

    // ---------------------------------------------------------------- model
    property int cols: 12
    property int rows: 12
    property int gap: 8
    property var items: []          // [{id, x, y, w, h, visible}], one per registry widget
    property bool ready: false      // first layout applied: enables move animations
    property string lastSaved: ""
    property Item active: null      // slot being moved / resized
    property string notice: ""

    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
    function overlaps(a, b) {
        return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
    }
    // minimum size in cells; registry values are for 12x12, scale for other grids
    function minW(id, c) { const i = DashRegistry.info(id); return clamp(Math.ceil((i?.minW ?? 1) * (c ?? cols) / 12), 1, c ?? cols) }
    function minH(id, r) { const i = DashRegistry.info(id); return clamp(Math.ceil((i?.minH ?? 1) * (r ?? rows) / 12), 1, r ?? rows) }

    function freeSpot(others, w, h, c, r) {
        for (let y = 0; y + h <= r; y++)
            for (let x = 0; x + w <= c; x++) {
                const t = { x, y, w, h };
                if (!others.some(o => overlaps(o, t))) return t;
            }
        return null;
    }

    // layout object (from the file or the defaults) -> clean model, or null if unusable
    function sanitize(o) {
        if (!o || typeof o !== "object" || !Array.isArray(o.widgets)) return null;
        const num = (v, lo, hi, d) => typeof v === "number" && isFinite(v) ? clamp(Math.round(v), lo, hi) : d;
        const c = num(o.cols, 1, 48, 12), r = num(o.rows, 1, 48, 12), g = num(o.gap, 0, 64, 8);
        const placed = [], out = [];
        for (const reg of DashRegistry.widgets) {
            const src = o.widgets.find(e => e && e.id === reg.id);
            const def = DashRegistry.defaultLayout.widgets.find(e => e.id === reg.id) ?? { w: reg.minW, h: reg.minH };
            const mw = minW(reg.id, c), mh = minH(reg.id, r);
            const it = { id: reg.id, visible: src ? src.visible !== false : false };
            it.w = num(src?.w, mw, c, clamp(def.w, mw, c));
            it.h = num(src?.h, mh, r, clamp(def.h, mh, r));
            it.x = num(src?.x, 0, c - it.w, 0);
            it.y = num(src?.y, 0, r - it.h, 0);
            if (it.visible && placed.some(p => overlaps(p, it))) {
                const s = freeSpot(placed, it.w, it.h, c, r) ?? freeSpot(placed, mw, mh, c, r);
                if (s) Object.assign(it, s); else it.visible = false;
            }
            if (it.visible) placed.push(it);
            out.push(it);
        }
        return { cols: c, rows: r, gap: g, items: out };
    }
    function apply(o) {
        const s = sanitize(o) ?? sanitize(DashRegistry.defaultLayout);
        cols = s.cols; rows = s.rows; gap = s.gap; items = s.items;
        if (!ready) Qt.callLater(() => root.ready = true);
    }
    function applyText(t) {
        if (t === lastSaved) return;       // our own write coming back
        let o = null;
        try { o = JSON.parse(t); } catch (e) { console.warn("widgets-layout.json: invalid JSON, using defaults:", e); }
        if (o !== null && sanitize(o) === null) console.warn("widgets-layout.json: unexpected format, using defaults");
        if (o === null || sanitize(o) === null) lastSaved = "";   // next save rewrites the file
        apply(o);
    }
    function serialize() {
        const lines = items.map(i => "    " + JSON.stringify({ id: i.id, x: i.x, y: i.y, w: i.w, h: i.h, visible: i.visible }));
        return `{\n  "cols": ${cols},\n  "rows": ${rows},\n  "gap": ${gap},\n  "widgets": [\n${lines.join(",\n")}\n  ]\n}\n`;
    }
    function save() {
        const t = serialize();
        if (t === lastSaved) return;
        lastSaved = t;
        file.setText(t);
    }
    function update(id, patch) {
        items = items.map(i => i.id === id ? Object.assign({}, i, patch) : i);
        save();
    }
    function fits(id, t) {
        if (t.x < 0 || t.y < 0 || t.x + t.w > cols || t.y + t.h > rows) return false;
        return !items.some(i => i.id !== id && i.visible && overlaps(i, t));
    }
    function hide(id) { update(id, { visible: false }) }
    function add(id) {
        const it = items.find(i => i.id === id);
        if (!it) return;
        const others = items.filter(i => i.visible);
        const s = freeSpot(others, it.w, it.h, cols, rows) ?? freeSpot(others, minW(id), minH(id), cols, rows);
        if (!s) {
            notice = `No free space for ${DashRegistry.info(id)?.name ?? id}: shrink or hide a widget first`;
            noticeTimer.restart();
            return;
        }
        update(id, Object.assign({ visible: true }, s));
    }
    function reset() {
        if (active) active.finish(false);
        apply(DashRegistry.defaultLayout);
        save();
    }
    function startEdit() {
        editMode = true;
        root.forceActiveFocus();
    }
    function finish() {
        if (active) active.finish(false);
        save();
        editMode = false;
    }

    // Test hooks: drive the same begin/drag/finish path the pointer uses, starting from
    // the card's centre (move) or the grabbed edge (resize); dx/dy in pixels.
    property var testSlot: null
    property point testStart: Qt.point(0, 0)
    function testBegin(id, kind, mask) {
        const i = DashRegistry.widgets.findIndex(w => w.id === id);
        const s = i >= 0 ? cards.itemAt(i) : null;
        if (!s || !s.shown) return;
        const h = s.home;
        testStart = Qt.point(mask & 1 ? h.x : mask & 4 ? h.x + h.width : h.x + h.width / 2,
                             mask & 2 ? h.y : mask & 8 ? h.y + h.height : h.y + h.height / 2);
        testSlot = s;
        s.begin(kind, mask, area, testStart.x, testStart.y);
    }
    function testDrag(dx, dy) { testSlot?.drag(area, testStart.x + dx, testStart.y + dy) }
    function testEnd() { testSlot?.finish(true); testSlot = null; }

    Timer { id: noticeTimer; interval: 2500; onTriggered: root.notice = "" }

    FileView {
        id: file
        path: root.layoutPath
        watchChanges: true          // hand edits of the JSON apply live
        atomicWrites: true          // temp file + rename
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.applyText(text())
        onLoadFailed: err => {
            root.apply(DashRegistry.defaultLayout);
            if (err === FileViewError.FileNotFound) root.save();   // write the defaults once
            else console.warn("widgets-layout.json: " + FileViewError.toString(err) + ", using defaults");
        }
    }

    // leave edit mode when the widgets workspace is left
    Connections {
        target: Globals
        function onDashboardOpenChanged() { if (!Globals.dashboardOpen && root.editMode) root.finish() }
    }

    // ---------------------------------------------------------------- entrance ("mosaic")
    // Each time the widgets workspace is shown, the cards pop in one by one in a diagonal
    // wave from the top-left (plus a little per-card jitter), over Hyprland's workspace fade.
    // introPlay(animate) fires once per show; every slot restarts its own delayed animation
    // (or just appears when animate is false, e.g. opening straight into the editor).
    // The reset to hidden waits until the workspace fade-out is over, so leaving looks normal.
    readonly property bool introOn: Globals.dashIntro === "mosaic"
    signal introPlay(bool animate)
    signal introHide()
    property real introBg: 1        // glass block + separators
    readonly property int introSpread: 420   // ms between the first and the last card
    Connections {
        target: Globals
        function onDashboardOpenChanged() {
            if (Globals.dashboardOpen) {
                introReset.stop();
                const animate = root.introOn && !root.editMode;
                root.introPlay(animate);
                if (animate) introBgAnim.restart(); else { introBgAnim.stop(); root.introBg = 1; }
            } else if (root.introOn) introReset.restart();
        }
    }
    Timer { id: introReset; interval: 450; onTriggered: { root.introBg = 0; root.introHide() } }
    NumberAnimation {
        id: introBgAnim
        target: root; property: "introBg"; from: 0; to: 1
        duration: 260; easing.type: Easing.OutCubic
    }

    focus: true
    Keys.onEscapePressed: ev => {
        if (root.editMode) { root.finish(); ev.accepted = true; }
        else if (DashState.mode !== "idle") { DashState.close(); ev.accepted = true; }
        else ev.accepted = false;
    }
    // keep keyboard focus here (for Esc) when a stage view with a text field goes away
    Connections {
        target: DashState
        function onModeChanged() { if (!root.activeFocus) root.forceActiveFocus() }
    }

    // ---------------------------------------------------------------- geometry
    // while editing, the toolbar gets a strip at the bottom
    property real reserve: editMode ? toolbar.height + 8 : 0
    Behavior on reserve { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    Item {
        id: area
        anchors { fill: parent; leftMargin: 8; rightMargin: 8; bottomMargin: 8 + root.reserve }

        readonly property real cellW: (width - (root.cols - 1) * root.gap) / root.cols
        readonly property real cellH: (height - (root.rows - 1) * root.gap) / root.rows
        readonly property real stepX: cellW + root.gap
        readonly property real stepY: cellH + root.gap

        function rectOf(c) {
            if (!c) return Qt.rect(0, 0, 0, 0);
            const l = Math.round(c.x * stepX), t = Math.round(c.y * stepY);
            const r = Math.round((c.x + c.w) * stepX - root.gap), b = Math.round((c.y + c.h) * stepY - root.gap);
            return Qt.rect(l, t, r - l, b - t);
        }

        // ---- grid overlay (edit mode): free cells; above the cards while dragging
        Item {
            anchors.fill: parent
            z: root.active ? 15 : 0
            opacity: root.editMode ? (root.active ? 0.7 : 1) : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            Repeater {
                model: root.cols * root.rows
                delegate: Rectangle {
                    required property int index
                    readonly property rect r: area.rectOf({ x: index % root.cols, y: Math.floor(index / root.cols), w: 1, h: 1 })
                    x: r.x; y: r.y; width: r.width; height: r.height
                    radius: Theme.radius
                    color: Qt.alpha(Theme.fg, 0.03)
                    border.width: 1
                    border.color: Qt.alpha(Theme.fgDim, 0.18)
                }
            }
        }

        // ---- drop preview, snapped to the grid
        Rectangle {
            id: ghost
            readonly property var t: root.active?.target ?? null
            readonly property bool ok: root.active?.targetOk ?? true
            readonly property rect r: area.rectOf(t)
            visible: root.active !== null && t !== null
            z: 16
            x: r.x; y: r.y; width: r.width; height: r.height
            radius: Theme.radius
            color: Qt.alpha(ok ? Theme.accent : Theme.error, 0.16)
            border.width: 2
            border.color: ok ? Theme.accent : Theme.error
            Behavior on x { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
                implicitWidth: sizeText.implicitWidth + 12
                implicitHeight: 20
                radius: Theme.radius
                color: ghost.ok ? Theme.accent : Theme.error
                Text {
                    id: sizeText
                    anchors.centerIn: parent
                    text: ghost.t ? `${ghost.t.w} × ${ghost.t.h}` + (ghost.ok ? "" : " · overlaps") : ""
                    color: Theme.bg
                    font.family: Theme.font
                    font.pixelSize: 11
                    font.bold: true
                }
            }
        }

        // ---- unified look: one glass block behind all cards + hairline separators
        readonly property var shownCells: root.items.filter(i => i.visible)
        readonly property rect blockRect: {
            const c = shownCells;
            if (!c.length) return Qt.rect(0, 0, 0, 0);
            let l = 1e9, t = 1e9, r = -1e9, b = -1e9;
            for (const i of c) {
                const q = rectOf(i);
                l = Math.min(l, q.x); t = Math.min(t, q.y);
                r = Math.max(r, q.x + q.width); b = Math.max(b, q.y + q.height);
            }
            return Qt.rect(l, t, r - l, b - t);
        }
        DashCard {
            visible: Globals.dashUnified && area.shownCells.length > 0
            glass: true
            z: 0
            opacity: root.introBg
            scale: 0.985 + 0.015 * root.introBg
            x: area.blockRect.x; y: area.blockRect.y
            width: area.blockRect.width; height: area.blockRect.height
        }
        Repeater {   // a card's left / top edge gets a hairline when another card is next to it
            model: Globals.dashUnified && !root.editMode ? area.shownCells : []
            delegate: Item {
                id: sep
                required property var modelData
                opacity: root.introBg
                readonly property rect r: area.rectOf(modelData)
                readonly property real inset: 0   // full length, so separators meet like a grid
                z: 1
                Rectangle {   // left edge
                    visible: sep.r.x > area.blockRect.x + 1
                    x: sep.r.x; y: sep.r.y + sep.inset
                    width: 1; height: Math.max(0, sep.r.height - 2 * sep.inset)
                    color: Qt.rgba(1, 1, 1, 0.06)
                }
                Rectangle {   // top edge
                    visible: sep.r.y > area.blockRect.y + 1
                    x: sep.r.x + sep.inset; y: sep.r.y
                    width: Math.max(0, sep.r.width - 2 * sep.inset); height: 1
                    color: Qt.rgba(1, 1, 1, 0.06)
                }
            }
        }

        // ---- the cards
        Repeater {
            id: cards
            model: DashRegistry.widgets
            delegate: Item {
                id: slot
                required property var modelData
                readonly property string wid: modelData.id
                readonly property var cell: root.items.find(i => i.id === wid) ?? null
                readonly property bool shown: cell !== null && cell.visible
                readonly property rect home: area.rectOf(cell)

                // ---- move / resize state
                property string op: ""            // "" | "move" | "resize"
                property bool follow: false       // pixel-follows the pointer (no animation)
                property int edges: 0             // resize: 1 left, 2 top, 4 right, 8 bottom
                property rect live: Qt.rect(0, 0, 0, 0)
                property rect startRect: Qt.rect(0, 0, 0, 0)
                property point startPos: Qt.point(0, 0)
                property var target: null         // snapped {x, y, w, h}
                property bool targetOk: true

                x: op ? live.x : home.x
                y: op ? live.y : home.y
                width: op ? live.width : home.width
                height: op ? live.height : home.height
                z: op ? 20 : (slotHover.hovered ? 2 : 1)
                Behavior on x { enabled: root.ready && !slot.follow; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: root.ready && !slot.follow; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                Behavior on width { enabled: root.ready && !slot.follow; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: root.ready && !slot.follow; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

                property real shownT: shown ? 1 : 0
                Behavior on shownT { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                opacity: shownT * enter
                scale: (0.96 + 0.04 * shownT) * (0.82 + 0.18 * enter)
                visible: opacity > 0
                transform: Translate { y: (1 - slot.enter) * 14 }

                // ---- mosaic entrance (see introPlay on root)
                property real enter: 1
                readonly property int introDelay: {
                    if (!cell) return 0;
                    const wave = ((cell.x + cell.w / 2) / root.cols + (cell.y + cell.h / 2) / root.rows) / 2;
                    let h = 0;
                    for (let i = 0; i < wid.length; i++) h = (h * 31 + wid.charCodeAt(i)) % 997;
                    return Math.round(wave * root.introSpread + (h % 7) * 12);
                }
                Connections {
                    target: root
                    function onIntroPlay(animate) {
                        introAnim.stop();
                        slot.enter = animate ? 0 : 1;
                        if (animate) introAnim.start();
                    }
                    function onIntroHide() { introAnim.stop(); slot.enter = 0; }
                }
                SequentialAnimation {
                    id: introAnim
                    PauseAnimation { duration: slot.introDelay }
                    NumberAnimation {
                        target: slot; property: "enter"; to: 1
                        duration: 380; easing.type: Easing.OutBack; easing.overshoot: 1.3
                    }
                }

                HoverHandler { id: slotHover }

                function begin(kind, edgeMask, ma, mx, my) {
                    if (!cell) return;
                    startPos = ma.mapToItem(area, mx, my);
                    startRect = home;
                    live = home;
                    edges = edgeMask;
                    target = { x: cell.x, y: cell.y, w: cell.w, h: cell.h };
                    targetOk = true;
                    follow = true;
                    op = kind;
                    root.active = slot;
                }
                function drag(ma, mx, my) {
                    if (!op) return;
                    const p = ma.mapToItem(area, mx, my);
                    const dx = p.x - startPos.x, dy = p.y - startPos.y;
                    const sx = area.stepX, sy = area.stepY, g = root.gap;
                    let t;
                    if (op === "move") {
                        const nx = root.clamp(startRect.x + dx, 0, area.width - startRect.width);
                        const ny = root.clamp(startRect.y + dy, 0, area.height - startRect.height);
                        live = Qt.rect(nx, ny, startRect.width, startRect.height);
                        t = { x: root.clamp(Math.round(nx / sx), 0, root.cols - cell.w),
                              y: root.clamp(Math.round(ny / sy), 0, root.rows - cell.h), w: cell.w, h: cell.h };
                    } else {
                        const mw = root.minW(wid), mh = root.minH(wid);
                        const mwPx = mw * area.cellW + (mw - 1) * g, mhPx = mh * area.cellH + (mh - 1) * g;
                        let l = startRect.x, tp = startRect.y, r = l + startRect.width, b = tp + startRect.height;
                        if (edges & 4) r = root.clamp(r + dx, l + mwPx, area.width);
                        if (edges & 1) l = root.clamp(l + dx, 0, r - mwPx);
                        if (edges & 8) b = root.clamp(b + dy, tp + mhPx, area.height);
                        if (edges & 2) tp = root.clamp(tp + dy, 0, b - mhPx);
                        live = Qt.rect(l, tp, r - l, b - tp);
                        let x0 = cell.x, x1 = cell.x + cell.w, y0 = cell.y, y1 = cell.y + cell.h;
                        if (edges & 4) x1 = root.clamp(Math.round((r + g) / sx), x0 + mw, root.cols);
                        if (edges & 1) x0 = root.clamp(Math.round(l / sx), 0, x1 - mw);
                        if (edges & 8) y1 = root.clamp(Math.round((b + g) / sy), y0 + mh, root.rows);
                        if (edges & 2) y0 = root.clamp(Math.round(tp / sy), 0, y1 - mh);
                        t = { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
                    }
                    target = t;
                    targetOk = root.fits(wid, t);
                }
                // commit (if the drop is valid) or snap back
                function finish(commit) {
                    if (!op) return;
                    const t = target;
                    if (commit && targetOk && t && (t.x !== cell.x || t.y !== cell.y || t.w !== cell.w || t.h !== cell.h))
                        root.update(wid, { x: t.x, y: t.y, w: t.w, h: t.h });
                    follow = false;     // animate from where it was dropped
                    op = "";
                    if (root.active === slot) root.active = null;
                }

                // ---- the widget itself; ignores input while editing
                Loader {
                    id: loader
                    anchors.fill: parent
                    active: slot.shown || slot.visible
                    asynchronous: false
                    source: Qt.resolvedUrl(slot.modelData.file)
                    enabled: !root.editMode
                    opacity: slot.op ? 0.85 : 1
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }

                // ---- edit chrome
                Item {
                    id: chrome
                    anchors.fill: parent
                    opacity: root.editMode ? 1 : 0
                    visible: opacity > 0
                    enabled: root.editMode
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radius
                        color: Qt.alpha(Theme.bg, slot.op ? 0.2 : (moveArea.containsMouse ? 0.12 : 0.3))
                        border.width: 2
                        border.color: slot.op && !slot.targetOk ? Theme.error : Theme.accent
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    // name badge
                    Rectangle {
                        anchors.centerIn: parent
                        implicitWidth: badgeRow.implicitWidth + 20
                        implicitHeight: 30
                        width: Math.min(implicitWidth, parent.width - 16)
                        radius: Theme.radius
                        color: Qt.alpha(Theme.bg, 0.85)
                        border.width: 1
                        border.color: Theme.outline
                        clip: true
                        RowLayout {
                            id: badgeRow
                            anchors.centerIn: parent
                            spacing: 8
                            Text {
                                text: Icons.move
                                color: Theme.accent
                                font.family: Theme.iconFont
                                font.pixelSize: 14
                            }
                            Text {
                                text: slot.modelData.name
                                color: Theme.fg
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize
                                font.bold: true
                            }
                            Text {
                                text: slot.cell ? `${slot.cell.w}×${slot.cell.h}` : ""
                                color: Theme.fgDim
                                font.family: Theme.font
                                font.pixelSize: 11
                            }
                        }
                    }

                    // drag anywhere to move
                    MouseArea {
                        id: moveArea
                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        onPressed: m => slot.begin("move", 0, moveArea, m.x, m.y)
                        onPositionChanged: m => { if (pressed) slot.drag(moveArea, m.x, m.y) }
                        onReleased: slot.finish(true)
                        onCanceled: slot.finish(false)
                    }

                    // resize handles: four edges + bottom-right corner
                    component Handle: MouseArea {
                        id: h
                        property int mask
                        hoverEnabled: true
                        preventStealing: true
                        onPressed: m => slot.begin("resize", mask, h, m.x, m.y)
                        onPositionChanged: m => { if (pressed) slot.drag(h, m.x, m.y) }
                        onReleased: slot.finish(true)
                        onCanceled: slot.finish(false)
                        Rectangle {   // grip bar shown on hover
                            anchors.centerIn: parent
                            visible: h.mask !== 12
                            width: (h.mask & 5) ? 4 : Math.min(40, h.width)
                            height: (h.mask & 5) ? Math.min(40, h.height) : 4
                            radius: Theme.radius
                            color: Theme.accent
                            opacity: h.containsMouse || h.pressed ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 100 } }
                        }
                    }
                    Handle { mask: 1; cursorShape: Qt.SizeHorCursor
                             anchors { left: parent.left; top: parent.top; bottom: parent.bottom; topMargin: 24; bottomMargin: 24 } width: 10 }
                    Handle { mask: 4; cursorShape: Qt.SizeHorCursor
                             anchors { right: parent.right; top: parent.top; bottom: parent.bottom; topMargin: 24; bottomMargin: 24 } width: 10 }
                    Handle { mask: 2; cursorShape: Qt.SizeVerCursor
                             anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: 24; rightMargin: 40 } height: 10 }
                    Handle { mask: 8; cursorShape: Qt.SizeVerCursor
                             anchors { bottom: parent.bottom; left: parent.left; right: parent.right; leftMargin: 24; rightMargin: 24 } height: 10 }
                    Handle {
                        id: corner
                        mask: 12
                        cursorShape: Qt.SizeFDiagCursor
                        anchors { right: parent.right; bottom: parent.bottom }
                        width: 24; height: 24
                        Rectangle {
                            anchors { fill: parent; margins: 3 }
                            radius: Theme.radius
                            color: corner.containsMouse || corner.pressed ? Theme.accent : Qt.alpha(Theme.bg, 0.85)
                            border.width: 1
                            border.color: Theme.accent
                            Text {
                                anchors.centerIn: parent
                                text: Icons.resize
                                color: corner.containsMouse || corner.pressed ? Theme.bg : Theme.accent
                                font.family: Theme.iconFont
                                font.pixelSize: 13
                            }
                        }
                    }

                    // hide
                    Rectangle {
                        anchors { right: parent.right; top: parent.top; margins: 6 }
                        width: 24; height: 24
                        radius: Theme.radius
                        color: closeArea.containsMouse ? Theme.error : Qt.alpha(Theme.bg, 0.85)
                        border.width: 1
                        border.color: closeArea.containsMouse ? Theme.error : Theme.outline
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Text {
                            anchors.centerIn: parent
                            text: Icons.close
                            color: closeArea.containsMouse ? Theme.bg : Theme.fg
                            font.family: Theme.iconFont
                            font.pixelSize: 14
                        }
                        MouseArea {
                            id: closeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.hide(slot.wid)
                        }
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- toolbar (edit mode)
    component ToolButton: Rectangle {
        id: tb
        property string glyph
        property string label
        property bool strong: false
        signal clicked()
        implicitWidth: tbRow.implicitWidth + 20
        implicitHeight: 28
        radius: Theme.radius
        color: strong ? (tbArea.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent)
                      : (tbArea.containsMouse ? Theme.hover : "transparent")
        border.width: strong ? 0 : 1
        border.color: tbArea.containsMouse ? Theme.primary : Theme.outline
        Behavior on color { ColorAnimation { duration: 100 } }
        RowLayout {
            id: tbRow
            anchors.centerIn: parent
            spacing: 6
            Text {
                text: tb.glyph
                color: tb.strong ? Theme.bg : Theme.primary
                font.family: Theme.iconFont
                font.pixelSize: 14
            }
            Text {
                text: tb.label
                color: tb.strong ? Theme.bg : Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
                font.bold: tb.strong
            }
        }
        MouseArea {
            id: tbArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tb.clicked()
        }
    }

    Rectangle {
        id: toolbar
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.editMode ? 8 : -height }
        Behavior on anchors.bottomMargin { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        opacity: root.editMode ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        z: 30
        width: Math.min(tbBar.implicitWidth + 24, root.width - 16)
        height: 44
        radius: Theme.radius
        color: "transparent"
        Glass {
            anchors.fill: parent
            z: -1
            fill: Theme.glassFillStrong
            edge: root.notice !== "" ? Theme.error : Theme.glassEdge
        }

        RowLayout {
            id: tbBar
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 12; rightMargin: 8 }
            clip: true
            spacing: 8

            Text {
                text: Icons.gridEdit
                color: Theme.primary
                font.family: Theme.iconFont
                font.pixelSize: Theme.fontSize + 3
            }
            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 60
                text: root.notice !== "" ? root.notice : "Drag to move · edges to resize · Esc to finish"
                color: root.notice !== "" ? Theme.error : Theme.fgDim
                font.family: Theme.font
                font.pixelSize: 11
                elide: Text.ElideRight
            }
            Rectangle { implicitWidth: 1; implicitHeight: 20; color: Theme.outline }

            Text {
                visible: root.items.every(i => i.visible)
                text: "All widgets shown"
                color: Qt.alpha(Theme.fgDim, 0.7)
                font.family: Theme.font
                font.pixelSize: 11
            }
            Repeater {
                model: root.items.filter(i => !i.visible).map(i => i.id)
                delegate: ToolButton {
                    required property string modelData
                    glyph: Icons.plus
                    label: DashRegistry.info(modelData)?.name ?? modelData
                    onClicked: root.add(modelData)
                }
            }
            Rectangle { implicitWidth: 1; implicitHeight: 20; color: Theme.outline }
            ToolButton { glyph: Icons.restore; label: "Reset to default"; onClicked: root.reset() }
            ToolButton { glyph: Icons.check; label: "Done"; strong: true; onClicked: root.finish() }
        }
    }

    // ---------------------------------------------------------------- edit button
    Rectangle {
        id: editButton
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 14; bottomMargin: 14 }
        z: 30
        width: 28; height: 28
        radius: Theme.radius
        color: editArea.containsMouse ? Theme.primary : "transparent"
        Glass { anchors.fill: parent; z: -1; visible: !editArea.containsMouse; shadowBlur: 8 }
        opacity: root.editMode ? 0 : (editArea.containsMouse ? 1 : 0.35)
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
        Behavior on color { ColorAnimation { duration: 100 } }
        Text {
            anchors.centerIn: parent
            text: Icons.pencil
            color: editArea.containsMouse ? Theme.bg : Theme.fg
            font.family: Theme.iconFont
            font.pixelSize: 14
        }
        MouseArea {
            id: editArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.startEdit()
        }
    }
}
