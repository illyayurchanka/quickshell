pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.common

// Session notification daemon (owns org.freedesktop.Notifications).
// Instantiated from shell.qml at startup so it runs while the dashboard is closed.
//  - history:  every tracked notification, newest first (dashboard list)
//  - toasts:   short popups (Toasts.qml) while the dashboard is closed and DND is off
Singleton {
    id: root

    // survives `qs` hot reloads (the server itself keeps its notifications via keepOnReload)
    PersistentProperties {
        id: persist
        reloadableId: "qs-notifs"
        property bool dnd: false
        property string times: "{}"   // JSON: notification id -> received (ms since epoch)
    }

    property alias dnd: persist.dnd
    readonly property var times: JSON.parse(persist.times)
    readonly property var history: server.trackedNotifications.values.slice().reverse()
    readonly property int count: server.trackedNotifications.values.length

    // ---------------- popups ----------------
    readonly property int toastMs: 5000
    readonly property int toastCriticalMs: 15000
    readonly property int maxToasts: 4
    // role `nid`: notification id; `until`/`total`: deadline + duration in ms
    readonly property ListModel toastModel: ListModel {}
    property bool toastsHovered: false   // hovering a toast pauses all timers
    property real now: Date.now()

    Timer {
        interval: 50
        repeat: true
        running: root.toastModel.count > 0
        onTriggered: {
            root.now = Date.now();
            for (let i = root.toastModel.count - 1; i >= 0; i--) {
                const t = root.toastModel.get(i);
                if (root.toastsHovered) root.toastModel.setProperty(i, "until", t.until + interval);
                else if (t.until <= root.now) root.hideToast(t.nid);
            }
        }
    }

    function byId(nid) {
        return server.trackedNotifications.values.find(n => n.id === nid) ?? null;
    }

    function showToast(n) {
        if (Globals.widgetsVisible) return;
        if (dnd && n.urgency !== NotificationUrgency.Critical) return;
        const total = n.urgency === NotificationUrgency.Critical ? toastCriticalMs : toastMs;
        for (let i = 0; i < toastModel.count; i++)
            if (toastModel.get(i).nid === n.id) toastModel.remove(i--);
        toastModel.insert(0, { nid: n.id, until: Date.now() + total, total: total });
        while (toastModel.count > maxToasts) toastModel.remove(toastModel.count - 1);
        now = Date.now();
    }

    // Removes the popup only; the notification stays in the history (unless transient).
    function hideToast(nid) {
        for (let i = 0; i < toastModel.count; i++) {
            if (toastModel.get(i).nid !== nid) continue;
            toastModel.remove(i);
            const n = byId(nid);
            if (n && n.transient) n.expire();
            return;
        }
    }

    function dropToast(nid) {
        for (let i = 0; i < toastModel.count; i++)
            if (toastModel.get(i).nid === nid) { toastModel.remove(i); return; }
    }

    function clearToasts() {
        while (toastModel.count > 0) hideToast(toastModel.get(0).nid);
    }

    // ---------------- actions ----------------
    function defaultAction(n) {
        return n?.actions.find(a => a.identifier === "default") ?? null;
    }
    function extraActions(n) {
        return n?.actions.filter(a => a.identifier !== "default" && a.text !== "") ?? [];
    }
    // What to focus for a notification: the sending process (claude-notify passes the
    // claude pid as x-claude-pid; libnotify adds sender-pid), its desktop entry, app name.
    function focusQuery(n) {
        const h = n?.hints ?? {};
        return {
            pid: Number(h["x-claude-pid"] ?? 0) || Number(h["sender-pid"] ?? 0) || 0,
            desktopEntry: n?.desktopEntry || h["desktop-entry"] || "",
            appName: n?.appName ?? "",
            cls: /^[\w.-]+$/.test(n?.appIcon ?? "") ? n.appIcon : ""
        };
    }
    // Click on a notification: dismiss the popup, run the default action if there is one,
    // and jump to the app's window (Hyprland ignores xdg-activation here, so apps can't
    // raise themselves). The history entry stays unless the action consumed it.
    // `done(focused, hadAction)` is called once the window lookup finished.
    function activate(n, done) {
        if (!n) return;
        const a = defaultAction(n);
        const q = focusQuery(n);   // read before invoke(): that may destroy n
        hideToast(n.id);
        if (a) a.invoke();
        AppFocus.focusApp(q, ok => { if (done) done(ok, a !== null); });
    }
    function dismiss(n) {
        if (!n) return;
        hideToast(n.id);
        n.dismiss();
    }
    function clearAll() {
        clearToasts();
        for (const n of server.trackedNotifications.values.slice()) n.dismiss();
    }

    // ---------------- presentation helpers ----------------
    function appIcon(n) {
        if (!n) return "";
        const i = n.appIcon ?? "";
        if (i.startsWith("/")) return "file://" + i;
        if (/^(file|image|qrc|https?):/.test(i)) return i;
        if (i) {
            const p = Quickshell.iconPath(i, true);
            if (p) return p;
        }
        const e = (n.desktopEntry && DesktopEntries.byId(n.desktopEntry))
               || (n.appName && DesktopEntries.heuristicLookup(n.appName));
        return e ? Quickshell.iconPath(e.icon, true) : "";
    }
    function image(n) {
        const i = n?.image ?? "";
        return i.startsWith("/") ? "file://" + i : i;
    }
    function received(n) { return n ? (times[n.id] ?? 0) : 0 }
    function ago(n, nowMs) {
        const t = received(n);
        if (!t) return "";
        const s = Math.max(0, Math.round((nowMs - t) / 1000));
        if (s < 60) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) return Math.floor(s / 3600) + "h";
        return Qt.formatDateTime(new Date(t), "dd MMM");
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: false
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true
        inlineReplySupported: false

        onNotification: n => {
            n.tracked = true;
            const t = Object.assign({}, root.times);
            t[n.id] = Date.now();
            persist.times = JSON.stringify(t);
            // replaced notifications (same id) update in place: re-show the popup
            n.summaryChanged.connect(() => root.showToast(n));
            n.bodyChanged.connect(() => root.showToast(n));
            const nid = n.id;
            n.closed.connect(() => root.dropToast(nid));
            root.showToast(n);
        }
    }

    // forget receive times of notifications that are gone
    onCountChanged: {
        const keep = {};
        for (const n of server.trackedNotifications.values)
            if (root.times[n.id] !== undefined) keep[n.id] = root.times[n.id];
        persist.times = JSON.stringify(keep);
    }

    // `qs ipc call notifications dnd|dndOn|dndOff|clear`
    IpcHandler {
        target: "notifications"
        function dnd(): void { root.dnd = !root.dnd }
        function dndOn(): void { root.dnd = true }
        function dndOff(): void { root.dnd = false }
        function clear(): void { root.clearAll() }
    }

    Connections {
        target: Globals
        function onWidgetsVisibleChanged() { if (Globals.widgetsVisible) root.clearToasts() }
    }
}
