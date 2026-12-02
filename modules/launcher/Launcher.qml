import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.common
import qs.services

Scope {
    id: root

    IpcHandler {
        target: "launcher"
        function toggle(): void { Globals.launcherOpen = !Globals.launcherOpen }
        function open(): void { Globals.launcherOpen = true }
        function close(): void { Globals.launcherOpen = false }
        // open straight into clipboard history (again: close)
        function clipboard(): void {
            if (Globals.launcherOpen && win.clipMode) { Globals.launcherOpen = false; return; }
            Globals.launcherOpen = true;
            win.toggled = "clip";
        }
    }

    PanelWindow {
        id: win
        visible: Globals.launcherOpen
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        // light dim below the qs-glass blur threshold (only the box gets blurred behind)
        color: Theme.glassBackdrop
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-launcher"
        WlrLayershell.keyboardFocus: Globals.launcherOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        onVisibleChanged: if (visible) { toggled = ""; search.text = ""; list.currentIndex = 0; search.forceActiveFocus() }

        // ── modes ────────────────────────────────────────────────
        // apps (default) · music: "m <query>" / "♪<query>" · clipboard: "c <query>";
        // Tab cycles apps → music → clipboard (Shift+Tab backwards).
        readonly property var modeOrder: ["apps", "music", "clip"]
        property string toggled: ""          // mode picked with Tab / IPC, "" = apps
        readonly property var prefix: search.text.match(/^(?:m\s+|♪\s*|c\s+)/)
        readonly property string mode: prefix ? (prefix[0].startsWith("c") ? "clip" : "music")
                                              : (toggled || "apps")
        readonly property bool musicMode: mode === "music"
        readonly property bool clipMode: mode === "clip"
        readonly property string query: search.text.slice(prefix ? prefix[0].length : 0).trim()
        readonly property string musicQuery: musicMode ? query : ""

        function toggleMode(back) {
            const i = modeOrder.indexOf(mode);
            const next = modeOrder[(i + (back ? modeOrder.length - 1 : 1)) % modeOrder.length];
            if (prefix) search.text = search.text.slice(prefix[0].length);
            toggled = next === "apps" ? "" : next;
            list.currentIndex = 0;
        }

        readonly property var appResults: {
            if (mode !== "apps") return [];
            const q = search.text.trim().toLowerCase();
            const apps = DesktopEntries.applications.values.filter(a => !a.noDisplay);
            if (!q) return apps.slice().sort((a, b) => a.name.localeCompare(b.name));
            const scored = [];
            for (const a of apps) {
                const name = a.name.toLowerCase();
                const hay = [a.genericName, a.comment, (a.keywords ?? []).join(" "), a.id].join(" ").toLowerCase();
                let s = -1;
                if (name.startsWith(q)) s = 0;
                else if (name.split(/\s+/).some(w => w.startsWith(q))) s = 1;
                else if (name.includes(q)) s = 2;
                else if (hay.includes(q)) s = 3;
                if (s >= 0) scored.push({ a, s });
            }
            scored.sort((x, y) => x.s - y.s || x.a.name.localeCompare(y.a.name));
            return scored.map(x => x.a);
        }

        // ── music (Cider) ────────────────────────────────────────
        readonly property var musicCommands: [
            { cmd: "playpause", title: "Play / Pause",   glyph: "󰐎", home: true,  keys: ["playpause", "toggle", "pp"] },
            { cmd: "next",      title: "Next track",     glyph: "󰒭", home: true,  keys: ["next", "skip"] },
            { cmd: "previous",  title: "Previous track", glyph: "󰒮", home: true,  keys: ["previous", "prev", "back"] },
            { cmd: "play",      title: "Play",           glyph: "󰐊", home: false, keys: ["play", "resume"] },
            { cmd: "pause",     title: "Pause",          glyph: "󰏤", home: false, keys: ["pause"] }
        ]

        property var songs: []
        property string songsQuery: ""      // query the current `songs` belong to
        property bool searching: false

        onMusicModeChanged: if (musicMode) Cider.refresh()
        onMusicQueryChanged: {
            if (!musicMode || !musicQuery) {
                debounce.stop();
                Cider.searchSeq++;            // drop in-flight responses
                searching = false;
                songs = [];
                songsQuery = "";
                return;
            }
            searching = true;
            debounce.restart();
        }

        Timer {
            id: debounce
            interval: 300
            onTriggered: {
                const q = win.musicQuery;
                Cider.search(q, (ok, found) => {
                    win.searching = false;
                    win.songs = found;
                    win.songsQuery = q;
                });
            }
        }

        readonly property var musicResults: {
            const out = [];
            const st = Cider.status;
            if (st === "offline")
                out.push({ kind: "hint", action: "launch", glyph: "󰗖", title: "Cider is not running",
                           sub: "Enter to start Cider (RPC expected on 127.0.0.1:10767)" });
            else if (st === "unauthorized")
                out.push(Cider.token
                    ? { kind: "hint", glyph: "󰌆", title: "Cider rejected the API token",
                        sub: "Check ~/.config/quickshell/cider-token against Cider → Settings → Connectivity" }
                    : { kind: "hint", glyph: "󰌆", title: "Cider: add API token to ~/.config/quickshell/cider-token",
                        sub: "Create one in Cider → Settings → Connectivity → Manage External Application Access" });

            const q = musicQuery.toLowerCase();
            const np = Cider.nowPlaying;
            for (const c of musicCommands) {
                const show = !q ? c.home : (q.length >= 2 && !/\s/.test(q) && c.keys.some(k => k.startsWith(q)));
                if (!show) continue;
                const sub = (c.cmd === "playpause" && np?.name) ? `${np.name} — ${np.artistName ?? ""}` : "Cider playback";
                out.push({ kind: "cmd", cmd: c.cmd, glyph: c.glyph, title: c.title, sub });
            }

            if (q) {
                if (searching)
                    out.push({ kind: "status", glyph: "󰝲", title: "Searching Apple Music…", sub: "" });
                else if (songsQuery === musicQuery && !songs.length && st === "ok")
                    out.push({ kind: "status", glyph: "", title: `Nothing found for “${musicQuery}”`, sub: "" });
                for (const s of songs) out.push(s);
            }
            return out;
        }

        // ── clipboard (cliphist) ─────────────────────────────────
        onClipModeChanged: if (clipMode) Clipboard.refresh()

        readonly property var clipResults: {
            if (!Clipboard.available)
                return [{ kind: "hint", glyph: "󰅍", title: "cliphist is not installed",
                          sub: "Install it and start `wl-paste --watch cliphist store`" }];
            const q = query.toLowerCase();
            const out = [];
            for (const e of Clipboard.entries) {
                const hay = e.image ? `image ${e.fmt} ${e.dims}` : e.text.toLowerCase();
                if (q && !hay.includes(q)) continue;
                out.push({
                    kind: "clip", entry: e, thumb: e.thumb,
                    glyph: e.image ? "󰋩" : "󰅍",
                    title: e.image ? `Image  ${e.dims}` : e.text.replace(/\s+/g, " ").trim(),
                    sub: e.image ? `${e.fmt.toUpperCase()} · ${e.size}` : ""
                });
            }
            if (!out.length)
                out.push({ kind: "status", glyph: "󰅍",
                           title: !Clipboard.loaded ? "Loading clipboard…"
                                : q ? `Nothing in the clipboard matches “${query}”` : "Clipboard history is empty", sub: "" });
            else if (!q)
                out.push({ kind: "wipe", glyph: "󰆴", title: "Clear clipboard history",
                           sub: `Removes all ${Clipboard.entries.length} entries` });
            return out;
        }

        readonly property var results: musicMode ? musicResults : clipMode ? clipResults : appResults

        // Shift+Delete in clipboard mode: drop the selected entry, keep the selection in place
        function removeCurrent() {
            const item = results[list.currentIndex];
            if (item?.kind !== "clip") return;
            const i = list.currentIndex;
            Clipboard.remove(item.entry);
            list.currentIndex = Math.min(i, results.length - 1);
        }

        function launch(entry) {
            if (!entry) return;
            entry.execute();
            Globals.launcherOpen = false;
        }

        function activate(item) {
            if (!item) return;
            switch (item.kind) {
            case "song": Cider.play(item.id); break;
            case "album": Cider.play(item.id, "albums"); break;
            case "cmd": Cider.command(item.cmd); break;
            case "hint":
                if (item.action !== "launch") return;
                Cider.launch();
                break;
            case "clip": Clipboard.copy(item.entry); break;
            case "wipe": Clipboard.wipe(); return;    // stays open (now empty)
            case "status": return;
            default: launch(item); return;     // DesktopEntry
            }
            Globals.launcherOpen = false;
        }

        function fmtDuration(ms) {
            const s = Math.round(ms / 1000);
            return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
        }

        // click outside closes
        MouseArea { anchors.fill: parent; onClicked: Globals.launcherOpen = false }

        Rectangle {
            id: box
            width: 560
            height: 440
            anchors.centerIn: parent
            radius: Theme.radius
            color: "transparent"

            Glass { anchors.fill: parent; z: -1; fill: Theme.glassFillStrong; shadowBlur: 24 }

            MouseArea { anchors.fill: parent }   // swallow clicks

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: Theme.radius
                    color: Theme.glassInner
                    border.color: search.activeFocus ? Qt.alpha(win.mode !== "apps" ? Theme.accent : Theme.primary, 0.8) : Theme.glassInnerBorder

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 10
                        Text {
                            text: win.musicMode ? "󰝚" : win.clipMode ? "󰅍" : ""
                            color: win.mode !== "apps" ? Theme.accent : Theme.primary
                            font.family: Theme.iconFont
                            font.pixelSize: 15
                        }
                        TextInput {
                            id: search
                            Layout.fillWidth: true
                            color: Theme.fg
                            selectionColor: Theme.hover
                            font.family: Theme.font
                            font.pixelSize: 16
                            clip: true
                            onTextChanged: list.currentIndex = 0

                            Text {
                                visible: !search.text
                                text: win.musicMode ? "Search Apple Music…  (or next, pause, prev)"
                                    : win.clipMode ? "Search clipboard…  (Enter copy · Shift+Del remove)"
                                    : "Search applications…  (Tab: music, clipboard)"
                                color: Theme.fgDim
                                font: search.font
                            }

                            Keys.onPressed: event => {
                                switch (event.key) {
                                case Qt.Key_Escape: Globals.launcherOpen = false; break;
                                case Qt.Key_Tab: win.toggleMode(false); break;
                                case Qt.Key_Backtab: win.toggleMode(true); break;
                                case Qt.Key_Delete:
                                    if (!(win.clipMode && (event.modifiers & Qt.ShiftModifier))) return;
                                    win.removeCurrent();
                                    break;
                                case Qt.Key_Down: list.incrementCurrentIndex(); break;
                                case Qt.Key_Up: list.decrementCurrentIndex(); break;
                                case Qt.Key_Return:
                                case Qt.Key_Enter: win.activate(win.results[list.currentIndex]); break;
                                case Qt.Key_Backspace:
                                    // Backspace on an empty field leaves a Tab-toggled mode
                                    if (!search.text && win.toggled) { win.toggled = ""; break; }
                                    return;
                                default:
                                    // Ctrl+N / Ctrl+P, Ctrl+J / Ctrl+K
                                    if (event.modifiers & Qt.ControlModifier) {
                                        if (event.key === Qt.Key_N || event.key === Qt.Key_J) list.incrementCurrentIndex();
                                        else if (event.key === Qt.Key_P || event.key === Qt.Key_K) list.decrementCurrentIndex();
                                        else return;
                                    } else return;
                                }
                                event.accepted = true;
                            }
                        }
                        Rectangle {
                            visible: win.mode !== "apps"
                            implicitWidth: modeLabel.implicitWidth + 14
                            implicitHeight: 24
                            radius: Theme.radius
                            color: Theme.glassActive
                            Text {
                                id: modeLabel
                                anchors.centerIn: parent
                                text: win.musicMode ? "Apple Music" : "Clipboard"
                                color: Theme.fg
                                font.family: Theme.font
                                font.pixelSize: 11
                            }
                        }
                    }
                }

                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: win.results
                    spacing: 2
                    highlightMoveDuration: 0
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property string kind: modelData.kind ?? "app"
                        readonly property bool isApp: kind === "app"
                        readonly property bool isSong: kind === "song" || kind === "album"
                        readonly property bool isAlbum: kind === "album"
                        readonly property bool hasArt: isSong || (row.modelData.thumb ?? "") !== ""
                        width: list.width
                        height: 44
                        radius: Theme.radius
                        color: ListView.isCurrentItem ? Theme.glassActive
                             : rowMouse.containsMouse ? Theme.glassHover : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 12

                            Item {
                                implicitWidth: row.isApp ? 26 : 32
                                implicitHeight: implicitWidth

                                IconImage {
                                    visible: row.isApp
                                    anchors.fill: parent
                                    implicitSize: 26
                                    source: row.isApp ? Quickshell.iconPath(row.modelData.icon, "application-x-executable") : ""
                                }
                                ClippingRectangle {
                                    visible: row.hasArt
                                    anchors.fill: parent
                                    radius: Theme.radius
                                    color: Theme.bgAlt
                                    Text {
                                        anchors.centerIn: parent
                                        visible: art.status !== Image.Ready
                                        text: row.isAlbum ? "󰀥" : row.isSong ? "󰎇" : "󰋩"
                                        color: Theme.fgDim
                                        font.family: Theme.iconFont
                                        font.pixelSize: 16
                                    }
                                    Image {
                                        id: art
                                        anchors.fill: parent
                                        source: row.isSong ? row.modelData.artwork : (row.modelData.thumb ?? "")
                                        sourceSize.width: 96
                                        sourceSize.height: 96
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: true
                                    }
                                }
                                Text {
                                    visible: !row.isApp && !row.hasArt
                                    anchors.centerIn: parent
                                    text: row.modelData.glyph ?? ""
                                    color: row.kind === "hint" ? Theme.warn
                                         : row.kind === "cmd" ? Theme.accent
                                         : row.kind === "wipe" ? Theme.error : Theme.fgDim
                                    font.family: Theme.iconFont
                                    font.pixelSize: 18
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    Layout.fillWidth: true
                                    text: row.isApp ? row.modelData.name : row.modelData.title
                                    color: row.kind === "status" ? Theme.fgDim : Theme.fg
                                    font.family: Theme.font
                                    font.pixelSize: 14
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    text: row.isApp ? (row.modelData.genericName || row.modelData.comment || "")
                                        : row.isAlbum ? ["Album", row.modelData.artist, row.modelData.year,
                                                         row.modelData.tracks ? `${row.modelData.tracks} tracks` : ""].filter(x => x).join("  ·  ")
                                        : row.isSong ? [row.modelData.artist, row.modelData.album].filter(x => x).join("  ·  ")
                                        : (row.modelData.sub ?? "")
                                    color: Theme.fgDim
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                            }
                            Rectangle {   // explicit badge
                                visible: row.isSong && row.modelData.explicit
                                implicitWidth: 15
                                implicitHeight: 15
                                radius: Theme.radius
                                color: "transparent"
                                border.color: Theme.fgDim
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: "E"
                                    color: Theme.fgDim
                                    font.family: Theme.font
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                            Text {
                                visible: row.isSong && row.modelData.duration > 0
                                text: row.isSong ? win.fmtDuration(row.modelData.duration) : ""
                                color: Theme.fgDim
                                font.family: Theme.font
                                font.pixelSize: 11
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: win.activate(row.modelData)
                        }
                    }
                }
            }
        }
    }
}
