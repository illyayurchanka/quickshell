pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.common

// Running Claude Code sessions from ~/.local/bin/qs-agents (read-only), shared by the full
// Agents view (DashAgents.qml) and the minimal card (DashMiniAgents.qml): one poller,
// every 2s while the widgets workspace is shown.
Singleton {
    id: root

    property var agents: []                                  // qs-agents output
    readonly property var byId: {
        const m = {};
        for (const a of agents) m[a.sessionId] = a;
        return m;
    }
    property real nowMs: Date.now()

    readonly property int busyCount: agents.filter(a => a.state === "busy").length
    readonly property int idleCount: agents.filter(a => a.state === "idle").length
    // other states (e.g. waiting for input), grouped by name
    readonly property var otherCounts: {
        const m = {};
        for (const a of agents)
            if (a.state !== "busy" && a.state !== "idle") m[a.state] = (m[a.state] ?? 0) + 1;
        return m;
    }
    // "2 working · 1 idle"
    readonly property string summary: {
        const parts = [];
        if (busyCount) parts.push(busyCount + " working");
        for (const k in otherCounts) parts.push(otherCounts[k] + " " + k);
        if (idleCount) parts.push(idleCount + " idle");
        return parts.join(" · ");
    }

    function poll() { if (!lister.running) lister.running = true }

    Process {
        id: lister
        command: [Quickshell.shellPath("scripts/qs-agents")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.agents = JSON.parse(text);
                } catch (e) {
                    root.agents = [];
                }
                root.nowMs = Date.now();
            }
        }
    }
    Component.onCompleted: poll()
    Timer {
        interval: 2000
        repeat: true
        running: Globals.widgetsVisible
        triggeredOnStart: true
        onTriggered: root.poll()
    }

    // session pid -> pid of the Hyprland client (terminal) it runs in -> focus it
    Process {
        id: locator
        stdout: StdioCollector {
            onStreamFinished: {
                const pid = parseInt(text.trim());
                // Hyprland 0.57 Lua dispatch syntax
                if (pid > 0) Hyprland.dispatch(`hl.dsp.focus({window="pid:${pid}"})`);
            }
        }
    }
    function focusAgent(pid) {
        if (locator.running) return;
        locator.command = [Quickshell.shellPath("scripts/qs-agents"), "--window", String(pid)];
        locator.running = true;
    }

    function elapsed(sinceSec) {
        const s = Math.max(0, Math.floor(nowMs / 1000 - sinceSec));
        if (s < 60) return s + "s";
        if (s < 3600) return Math.floor(s / 60) + "m";
        if (s < 86400) {
            const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
            return m > 0 ? `${h}h ${m}m` : `${h}h`;
        }
        return Math.floor(s / 86400) + "d";
    }
    function stateColor(state) {
        return state === "busy" ? Theme.accent : state === "idle" ? Theme.fgDim : Theme.warn;
    }
}
