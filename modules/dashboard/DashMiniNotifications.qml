import QtQuick
import qs.common
import qs.services

// Minimal Notifications card: count + the newest one (data: Notifs).
DashMini {
    mode: "notifications"
    title: "Notifications"
    glyph: Notifs.dnd ? Icons.bellSleep : Icons.bell
    readonly property var latest: Notifs.history[0] ?? null
    number: String(Notifs.count)
    muted: Notifs.count === 0
    caption: Notifs.dnd ? "· do not disturb" : (Notifs.count === 1 ? "notification" : "notifications")
    line: latest ? ((latest.appName ? latest.appName + " · " : "") + (latest.summary || latest.body || ""))
                 : "All caught up"
}
