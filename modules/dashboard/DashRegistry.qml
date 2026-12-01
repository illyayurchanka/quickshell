pragma Singleton
import QtQuick
import Quickshell
import qs.common

// Widgets that can be placed on the widgets workspace (Dashboard.qml / DashGrid.qml).
// id -> component file, display name, glyph, minimum size in grid cells (for the
// default 12x12 grid; scaled when the layout file uses another grid).
// The layout itself lives in ~/.config/quickshell/widgets-layout.json.
Singleton {
    readonly property var widgets: [
        { id: "stage",              file: "DashStage.qml",             name: "Stage",                 glyph: Icons.sparkle,    minW: 4, minH: 6 },
        { id: "gmail-mini",         file: "DashMiniGmail.qml",         name: "Gmail (minimal)",       glyph: Icons.gmail,      minW: 2, minH: 2 },
        { id: "agents-mini",        file: "DashMiniAgents.qml",        name: "Agents (minimal)",      glyph: Icons.robot,      minW: 2, minH: 2 },
        { id: "notifications-mini", file: "DashMiniNotifications.qml", name: "Notifications (minimal)", glyph: Icons.bell,     minW: 2, minH: 2 },
        { id: "clock",              file: "DashClock.qml",             name: "Clock & calendar",      glyph: Icons.calendar,   minW: 2, minH: 3 },
        { id: "stats",              file: "DashStats.qml",             name: "System",                glyph: Icons.chip,       minW: 2, minH: 5 },
        { id: "media",              file: "DashMedia.qml",             name: "Now playing",           glyph: Icons.musicNote,  minW: 3, minH: 3 },
        { id: "gmail",              file: "DashGmail.qml",             name: "Gmail",                 glyph: Icons.gmail,      minW: 3, minH: 3 },
        { id: "tray",               file: "DashTray.qml",              name: "Tray & controls",       glyph: Icons.tray,       minW: 2, minH: 2 },
        { id: "agents",             file: "DashAgents.qml",            name: "Agents",                glyph: Icons.robot,      minW: 2, minH: 3 },
        { id: "notifications",      file: "DashNotifications.qml",     name: "Notifications",         glyph: Icons.bell,       minW: 3, minH: 3 },
        { id: "workspaces",         file: "DashWorkspaces.qml",        name: "Workspaces",            glyph: Icons.workspaces, minW: 3, minH: 3 },
        { id: "procs",              file: "DashProcs.qml",             name: "htop",                  glyph: Icons.terminal,   minW: 3, minH: 4 }
    ]

    function info(id) { return widgets.find(w => w.id === id) ?? null }

    // Default arrangement on 12x12 cells of the 1440x960 screen:
    //   left   three equal minimal cards (Gmail, Agents, Notifications)
    //   centre the stage (idle / to-dos / full views), tray icons in its footer
    //   right  clock + calendar, now playing, htop
    // The full Gmail / Agents / Notifications cards, the tray card, System and Workspaces
    // stay available in the layout editor.
    readonly property var defaultLayout: ({
        cols: 12, rows: 12, gap: 0,   // 0: cards share one glass block (Globals.dashUnified)
        widgets: [
            { id: "stage",              x: 3, y: 3, w: 6, h: 9,  visible: true },
            { id: "gmail-mini",         x: 0, y: 0, w: 3, h: 4,  visible: true },
            { id: "agents-mini",        x: 0, y: 4, w: 3, h: 4,  visible: true },
            { id: "notifications-mini", x: 0, y: 8, w: 3, h: 4,  visible: true },
            { id: "clock",              x: 9, y: 0, w: 3, h: 5,  visible: true },
            { id: "media",              x: 3, y: 0, w: 6, h: 3,  visible: true },
            { id: "procs",              x: 9, y: 5, w: 3, h: 7,  visible: true },
            { id: "stats",              x: 0, y: 0, w: 3, h: 6,  visible: false },
            { id: "gmail",              x: 3, y: 0, w: 5, h: 6,  visible: false },
            { id: "tray",               x: 3, y: 10, w: 6, h: 2, visible: false },
            { id: "agents",             x: 8, y: 0, w: 4, h: 3,  visible: false },
            { id: "notifications",      x: 8, y: 3, w: 4, h: 9,  visible: false },
            { id: "workspaces",         x: 0, y: 0, w: 4, h: 4,  visible: false }
        ]
    })
}
