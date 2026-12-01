pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property bool launcherOpen: false
    property bool settingsOpen: false
    // Widgets ("dashboard") live in a real window on their own workspace (Dashboard.qml).
    readonly property int widgetsWorkspace: 10
    // true while the widgets workspace is shown on a monitor (kept in sync by Dashboard.qml)
    property bool dashboardOpen: false
    // widgets workspace drawn as one glass block with hairline separators (DashGrid.qml),
    // like the control panel, instead of separate floating cards
    property bool dashUnified: true
    // entrance animation of the widget cards when the widgets workspace is shown
    // (DashGrid.qml): "mosaic" = cards pop in in a staggered diagonal wave, "none" = off
    property string dashIntro: "mosaic"
    // ask Dashboard.qml to "open" (go to the widgets workspace), "close" (back to the
    // previous workspace) or "toggle"
    signal dashboardRequest(string action)
    // ask every BarPill to "open" (gear expand), "close" or "toggle"
    // (`qs ipc call bar ...`, bound to 4-finger swipes in hyprland.lua)
    signal barRequest(string action)

    // left-side panel (SidePanel.qml): compact hub with the mini cards + calendar on the
    // left and the notifications / mail / agents / todo views in the centre; toggled with
    // `qs ipc call sidepanel ...` (SUPER+A in hyprland.lua)
    property bool sidebarOpen: false
    // true while the dashboard OR the sidebar is shown: services and animations that
    // serve both run then (Notifs, GmailFeed, AgentsFeed, LogseqTodo, the clock, ...)
    readonly property bool widgetsVisible: dashboardOpen || sidebarOpen

    // real htop over the procs card (HtopDock.qml): the card's content area in global
    // layout pixels (set by DashProcs.qml) and whether the terminal window is mapped
    property rect htopRect: Qt.rect(0, 0, 0, 0)
    property bool htopMapped: false

    // Quickshell 0.3.2 parses Hyprland 0.57's j/workspaces with id = -1 for every workspace
    // except the focused one (only the name survives), so recover numeric ids from the name.
    function wsId(w) {
        if (!w) return -1;
        if (w.id > 0) return w.id;
        const n = parseInt(w.name, 10);
        return String(n) === String(w.name) ? n : -1;
    }
}
