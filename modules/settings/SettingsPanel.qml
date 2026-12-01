import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.common

// Quick-settings popup ("cyberpunk" control center) under the bar's top-left logo.
// Open state lives in Globals.settingsOpen (logo click, `qs ipc call settings toggle`).
// The panel itself is SettingsBody.qml; this file only hosts it in a layer-shell overlay.
Scope {
    id: root

    IpcHandler {
        target: "settings"
        function toggle(): void { Globals.settingsOpen = !Globals.settingsOpen }
        function open(): void { Globals.settingsOpen = true }
        function close(): void { Globals.settingsOpen = false }
        // open on a detail page: wifi | bt | audio
        function openPage(page: string): void { body.page = page; Globals.settingsOpen = true }
    }

    // only one overlay at a time
    Connections {
        target: Globals
        function onSettingsOpenChanged() { if (Globals.settingsOpen) Globals.launcherOpen = false }
        function onLauncherOpenChanged() { if (Globals.launcherOpen) Globals.settingsOpen = false }
    }

    PanelWindow {
        id: win
        visible: Globals.settingsOpen
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "qs-settings"   // blurred by the qs-glass layer rule
        WlrLayershell.keyboardFocus: Globals.settingsOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        onVisibleChanged: if (visible) body.focusKeys()

        // click outside closes (also covers the bar, so the logo click closes it too)
        MouseArea { anchors.fill: parent; onClicked: Globals.settingsOpen = false }

        SettingsBody {
            id: body
            anchors.centerIn: parent
            width: Math.min(1080, win.width - 24)
            height: Math.min(360, win.height - Theme.barHeight - 20)
            active: Globals.settingsOpen
            onCloseRequested: Globals.settingsOpen = false
        }
    }
}
