import QtQuick
import qs.common
import qs.services

// Minimal Agents card: sessions working + the most recently active one (data: AgentsFeed).
DashMini {
    mode: "agents"
    title: "Agents"
    glyph: Icons.robot
    readonly property var latest: AgentsFeed.agents.slice().sort((a, b) => (b.since ?? 0) - (a.since ?? 0))[0] ?? null
    function dir(a) {
        const c = a.cwd ?? "";
        return c === "~" ? "~" : c.split("/").filter(p => p !== "").pop() ?? "/";
    }
    number: String(AgentsFeed.busyCount)
    muted: AgentsFeed.busyCount === 0
    pulse: AgentsFeed.busyCount > 0
    caption: AgentsFeed.agents.length > AgentsFeed.busyCount
             ? `working · ${AgentsFeed.agents.length - AgentsFeed.busyCount} other` : "working"
    line: latest ? `${latest.name ?? ""} · ${dir(latest)} · ${latest.state} ${AgentsFeed.elapsed(latest.since ?? 0)}`
                 : "No agents running"
}
