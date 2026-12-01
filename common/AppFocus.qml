pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Jump to an app's window: AppFocus.focusApp({pid, busName, desktopEntry, appName, cls}, done)
// finds the best-matching Hyprland client and focuses it (switching workspace if needed).
// Lookup order:
//   a. pid (or the pid owning the D-Bus name `busName`): walk up the parent pids
//      (/proc/<pid>/stat) until one owns a client window
//   b. class == desktopEntry / appName / cls / the entry's StartupWMClass (case-insensitive)
//   c. fuzzy: class or title contains the app name
// Several matches: the most recently focused window wins.
// The lookup runs `hyprctl clients -j` + /proc in a Process, so it is asynchronous:
// focusApp returns false when there is nothing to look up, otherwise true, and the
// optional `done(ok)` callback gets whether a window was found and focused.
Singleton {
    id: root

    // walks the pid chain and prints it ("PIDS <pid> <ppid> ..."), then the client list
    readonly property string script: `
        p=$1
        if [ -z "$p" ] && [ -n "$2" ]; then
            p=$(busctl --user status "$2" 2>/dev/null | sed -n 's/^PID=//p')
        fi
        chain= n=0
        while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null && [ $n -lt 64 ]; do
            chain="$chain $p"; n=$((n + 1))
            s=$(cat "/proc/$p/stat" 2>/dev/null) || break
            s=\${s##*") "}
            set -- $s
            p=$2
        done
        echo "PIDS$chain"
        hyprctl clients -j`

    function norm(s) { return String(s ?? "").toLowerCase().replace(/\.desktop$/, "") }
    function squash(s) { return norm(s).replace(/[^a-z0-9]/g, "") }

    // class names the app may use, lowercased
    function classCandidates(q) {
        const out = [];
        const add = s => { const v = norm(s); if (v && !out.includes(v)) out.push(v); };
        add(q.cls);
        for (const id of [q.desktopEntry, q.appName]) {
            if (!id) continue;
            add(id);
            const e = DesktopEntries.byId(String(id).replace(/\.desktop$/, ""))
                   ?? DesktopEntries.heuristicLookup(String(id));
            if (e) { add(e.startupClass); add(e.id); }
        }
        return out;
    }

    // never "jump" to our own widgets window
    function eligible(c) {
        return c.mapped !== false && c.title !== "qs-widgets" && c.class !== "org.quickshell"
            && (c.workspace?.id ?? 0) !== 0;
    }

    function pick(cands) {
        return cands.slice().sort((a, b) => (a.focusHistoryID ?? 1e9) - (b.focusHistoryID ?? 1e9))[0] ?? null;
    }

    function best(q, pids, clients) {
        clients = clients.filter(eligible);
        // a. pid chain
        for (const p of pids) {
            const c = pick(clients.filter(c => c.pid === p));
            if (c) return c;
        }
        // b. exact class
        const names = classCandidates(q);
        let c = pick(clients.filter(c => names.includes(norm(c.class)) || names.includes(norm(c.initialClass))));
        if (c) return c;
        // c. fuzzy class / title against the app name
        const app = squash(q.appName || q.cls || q.desktopEntry);
        if (app.length < 3) return null;
        c = pick(clients.filter(c => {
            const k = squash(c.class);
            return k.length >= 3 && (k.includes(app) || app.includes(k));
        }));
        if (c) return c;
        return pick(clients.filter(c => squash(c.title).includes(app)));
    }

    function focusClient(c) {
        // Hyprland 0.57 Lua dispatch; focusing a window on another workspace switches to it
        Hyprland.dispatch(`hl.dsp.focus({window="address:${c.address}"})`);
    }

    function focusApp(q, done) {
        q = q ?? {};
        const pid = Number(q.pid) > 1 ? String(Math.floor(Number(q.pid))) : "";
        const bus = q.busName ? String(q.busName) : "";
        if (!pid && !bus && !q.desktopEntry && !q.appName && !q.cls) {
            if (done) done(false);
            return false;
        }
        const proc = lookup.createObject(root, {
            command: ["sh", "-c", script, "sh", pid, bus],
            query: q,
            done: done ?? null
        });
        proc.running = true;
        return true;
    }

    Component {
        id: lookup
        Process {
            id: proc
            property var query
            property var done
            stdout: StdioCollector {
                onStreamFinished: {
                    let ok = false;
                    try {
                        const nl = text.indexOf("\n");
                        const pids = text.slice(0, nl).split(" ").slice(1).map(Number).filter(n => n > 1);
                        const c = root.best(proc.query, pids, JSON.parse(text.slice(nl + 1)));
                        if (c) { root.focusClient(c); ok = true; }
                    } catch (e) {
                        console.warn("AppFocus: lookup failed:", e);
                    }
                    if (proc.done) proc.done(ok);
                    proc.destroy();
                }
            }
        }
    }
}
