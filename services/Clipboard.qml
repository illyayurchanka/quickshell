pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Clipboard history backed by cliphist (~/.local/bin/cliphist, store fed by
// `wl-paste --watch cliphist store` from Hyprland autostart). Image entries get a
// decoded copy in $XDG_RUNTIME_DIR/qs-clip/<id> for thumbnails (newest 40 only).
Singleton {
    id: root

    readonly property string dir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-clip"
    readonly property var env: ["env", "PATH=" + Quickshell.env("HOME") + "/.local/bin:" + Quickshell.env("PATH")]

    // [{ id, line, text, image, fmt, size, dims, thumb }] newest first
    property var entries: []
    property bool loaded: false
    property bool available: true      // false when cliphist is missing

    function refresh() {
        if (lister.running) { lister.pending = true; return; }
        lister.running = true;
    }

    // cliphist decode needs the whole "id<TAB>preview" line on stdin
    function copy(e) {
        if (!e) return;
        Quickshell.execDetached(env.concat(["sh", "-c", 'printf "%s\\n" "$1" | cliphist decode | wl-copy', "sh", e.line]));
    }
    function remove(e) {
        if (!e) return;
        root.entries = root.entries.filter(x => x.id !== e.id);   // optimistic
        runner.exec(env.concat(["sh", "-c", 'printf "%s\\n" "$1" | cliphist delete; rm -f "$2/$3"', "sh", e.line, root.dir, e.id]));
    }
    function wipe() {
        root.entries = [];
        runner.exec(env.concat(["sh", "-c", 'cliphist wipe; rm -rf "$1"', "sh", root.dir]));
    }

    function parse(out) {
        const res = [];
        for (const line of out.split("\n")) {
            const tab = line.indexOf("\t");
            if (tab <= 0) continue;
            const id = line.slice(0, tab);
            const preview = line.slice(tab + 1);
            const m = preview.match(/^\[\[ binary data (.+) (\w+) (\d+x\d+) \]\]$/);
            const img = m !== null && /^(png|jpe?g|webp|gif|bmp)$/.test(m[2]);
            res.push({
                id, line,
                text: m ? "" : preview,
                image: m !== null,
                fmt: m ? m[2] : "",
                size: m ? m[1] : "",
                dims: m ? m[3] : "",
                thumb: img ? "file://" + root.dir + "/" + id : ""
            });
        }
        return res;
    }

    Process {
        id: lister
        property bool pending: false
        command: root.env.concat(["sh", "-c", `
            command -v cliphist >/dev/null || { echo "__NO_CLIPHIST__"; exit 0; }
            d="$1"; mkdir -p "$d"
            cliphist list | head -n 500 > "$d/list"
            # decode the newest image entries for thumbnails (kept until removed)
            grep -E '^[0-9]+\t\\[\\[ binary data .* (png|jpe?g|webp|gif|bmp) [0-9]+x[0-9]+ \\]\\]$' "$d/list" | head -n 40 |
            while IFS= read -r l; do
                id=\${l%%\t*}
                [ -s "$d/$id" ] || printf '%s\\n' "$l" | cliphist decode > "$d/$id"
            done
            cat "$d/list"
        `, "sh", root.dir])
        stdout: StdioCollector {
            onStreamFinished: {
                root.available = !text.startsWith("__NO_CLIPHIST__");
                root.entries = root.available ? root.parse(text) : [];
                root.loaded = true;
            }
        }
        onExited: if (pending) { pending = false; running = true; }
    }

    Process {
        id: runner
        onExited: root.refresh()
    }
}
