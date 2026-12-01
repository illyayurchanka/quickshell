pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Logseq journal to-dos through ~/.local/bin/qs-logseq (Logseq's local HTTP API server;
// see that script). Used by the stage's to-do view (DashTodo.qml) and the calendar dots
// (DashClock.qml).
//  - `date` follows DashState.todoDate; the list loads while the to-do view is shown and
//    refreshes every 30s there (edits made in Logseq show up)
//  - toggle / remove / add update the list right away, then run the script (one at a
//    time, in order) and reload
//  - monthDays: days of the calendar's month with tasks, for the dots
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/qs-logseq")
    // extra script options, e.g. QS_LOGSEQ_ARGS="--url http://127.0.0.1:12399/api" (testing)
    readonly property var cmd: [script].concat(String(Quickshell.env("QS_LOGSEQ_ARGS") ?? "").split(" ").filter(a => a !== ""))

    readonly property string date: DashState.todoDate
    property var tasks: []              // [{uuid, text, status, done, pending?}]
    // "loading" (nothing yet) | "ok" | "offline" | "no-token" | "unauthorized" | "error"
    property string status: "loading"
    property string error: ""           // message for "error" / a failed change
    property string page: ""            // journal page title
    property string url: ""             // logseq://graph/<graph>?page=<page>
    property string graph: ""
    property bool loading: lister.running

    property string month: ""           // YYYY-MM shown by the calendar
    property var monthDays: ({})        // "YYYY-MM-DD" -> {open, total}

    readonly property bool connected: status === "ok"
    readonly property bool needsSetup: status === "offline" || status === "no-token" || status === "unauthorized"
    readonly property bool active: Globals.widgetsVisible && DashState.mode === "todo"

    function parse(text) {
        const t = (text ?? "").trim();
        if (t === "") return { ok: false, error: "qs-logseq printed nothing" };
        try { return JSON.parse(t.split("\n").pop()); }
        catch (e) { return { ok: false, error: "qs-logseq printed invalid JSON" }; }
    }
    function setupState(err) {
        return err === "offline" || err === "no-token" || err === "unauthorized";
    }

    // ---------------------------------------------------------------- list
    property bool reloadPending: false
    function reload() {
        if (lister.running) { reloadPending = true; return; }
        lister.forDate = date;
        lister.command = cmd.concat(["list", date]);
        lister.running = true;
    }
    Process {
        id: lister
        property string forDate: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const r = root.parse(text);
                if (lister.forDate !== root.date) return;        // stepped on meanwhile
                if (r.ok) {
                    root.tasks = r.tasks ?? [];
                    root.page = r.page ?? "";
                    root.url = r.url ?? "";
                    root.graph = r.graph ?? "";
                    root.status = "ok";
                    root.error = "";
                } else {
                    root.url = r.url ?? root.url;
                    root.status = root.setupState(r.error) ? r.error : "error";
                    root.error = root.setupState(r.error) ? "" : (r.error ?? "unknown error");
                    root.tasks = [];
                }
            }
        }
        onRunningChanged: if (!running && root.reloadPending) { root.reloadPending = false; Qt.callLater(root.reload); }
    }

    onDateChanged: {
        // don't show the previous day's tasks under the new date
        tasks = [];
        if (status === "ok") status = "loading";
        if (active) reload();
    }
    onActiveChanged: if (active) reload()
    Timer {
        interval: 30000
        repeat: true
        running: root.active
        onTriggered: if (!mutator.running) root.reload()
    }

    // ---------------------------------------------------------------- changes
    property var queue: []              // [[args...], ...]
    function enqueue(args) {
        queue = queue.concat([args]);
        if (!mutator.running) next();
    }
    function next() {
        if (queue.length === 0) { reload(); loadMonth(month, true); return; }
        const a = queue[0];
        queue = queue.slice(1);
        mutator.command = cmd.concat(a);
        mutator.running = true;
    }
    Process {
        id: mutator
        stdout: StdioCollector {
            onStreamFinished: {
                const r = root.parse(text);
                if (!r.ok) {
                    if (root.setupState(r.error)) root.status = r.error;
                    else root.error = r.error ?? "unknown error";
                }
            }
        }
        onRunningChanged: if (!running) Qt.callLater(root.next)
    }

    function toggle(uuid) {
        if (!uuid) return;
        tasks = tasks.map(t => t.uuid === uuid
            ? Object.assign({}, t, { done: !t.done, status: t.done ? "todo" : "done" }) : t);
        error = "";
        enqueue(["toggle", uuid]);
    }
    function remove(uuid) {
        if (!uuid) return;
        tasks = tasks.filter(t => t.uuid !== uuid);
        error = "";
        enqueue(["delete", uuid]);
    }
    function add(text) {
        const t = String(text ?? "").trim();
        if (t === "" || !connected) return false;
        tasks = tasks.concat([{ uuid: "", text: t, status: "todo", done: false, pending: true }]);
        error = "";
        enqueue(["add", date, t]);
        return true;
    }

    // ---------------------------------------------------------------- calendar dots
    function loadMonth(m, force) {
        if (!m) return;
        if (m === month && !force && dayser.running) return;
        if (m !== month) monthDays = ({});
        month = m;
        if (dayser.running) { dayser.again = true; return; }
        dayser.forMonth = m;
        dayser.command = cmd.concat(["days", m]);
        dayser.running = true;
    }
    Process {
        id: dayser
        property string forMonth: ""
        property bool again: false
        stdout: StdioCollector {
            onStreamFinished: {
                const r = root.parse(text);
                if (dayser.forMonth !== root.month) return;
                root.monthDays = r.ok ? (r.days ?? {}) : ({});
                if (!r.ok && root.setupState(r.error) && root.status !== "ok") root.status = r.error;
            }
        }
        onRunningChanged: if (!running && again) { again = false; Qt.callLater(() => root.loadMonth(root.month, true)); }
    }

    // ---------------------------------------------------------------- open
    function openInLogseq() {
        Globals.dashboardRequest("close");      // Logseq shows up on a normal workspace
        if (url !== "") Quickshell.execDetached(["xdg-open", url]);
        else Quickshell.execDetached(["gtk-launch", "logseq"]);
    }
    function startLogseq() {
        Globals.dashboardRequest("close");
        Quickshell.execDetached(["gtk-launch", "logseq"]);
    }
}
