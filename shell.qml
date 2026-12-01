//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    Wallpaper {}

    Variants {
        model: Quickshell.screens
        Bar {}
    }

    Launcher {}
    SettingsPanel {}
    Dashboard {}
    Screenshot {}   // region picker for ~/.local/bin/qs-screenshot
    ChessBoard {}

    // notification daemon (Notifs singleton) + popups; created at startup so it runs
    // for the whole session, also while the dashboard is closed
    Toasts {}
    Osd {}          // volume / mic / brightness / keyboard layout popups (qs ipc call osd ...)
    Component.onCompleted: Notifs.count

    // gear pill expand / collapse from outside (4-finger touchpad swipe in hyprland.lua)
    IpcHandler {
        target: "bar"
        function open(): void { Globals.barRequest("open") }
        function close(): void { Globals.barRequest("close") }
        function toggle(): void { Globals.barRequest("toggle") }
    }
}
