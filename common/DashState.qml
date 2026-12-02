pragma Singleton
import QtQuick
import Quickshell

// What the sidebar's centre "stage" shows (SidePanel.qml):
//   "idle"           nothing
//   "todo"           Logseq to-dos of `todoDate` (clicking a day in the calendar)
//   "gmail" | "agents" | "notifications"   full view of that feed (the counters at the
//                    top open / close these; clicking the active one again goes back to idle)
// Closing the sidebar keeps the mode.
Singleton {
    id: root

    readonly property var modes: ["idle", "todo", "gmail", "agents", "notifications"]
    property string mode: "idle"
    property string todoDate: iso(new Date())      // YYYY-MM-DD

    function iso(d) {
        return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
    }
    function parse(s) {               // YYYY-MM-DD -> local Date
        const p = String(s).split("-").map(Number);
        return new Date(p[0], (p[1] || 1) - 1, p[2] || 1);
    }

    function open(m) { if (modes.indexOf(m) >= 0) mode = m }
    function close() { mode = "idle" }
    function toggle(m) { if (mode === m) close(); else open(m) }

    // calendar day click: open that day's to-dos; the same day again closes the view
    function openTodo(date) {
        const s = typeof date === "string" ? date : iso(date);
        if (mode === "todo" && todoDate === s) { close(); return; }
        todoDate = s;
        mode = "todo";
    }
    function stepTodo(days) {
        const d = parse(todoDate);
        d.setDate(d.getDate() + days);
        todoDate = iso(d);
    }
}
