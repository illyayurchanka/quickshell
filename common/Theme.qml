pragma Singleton
import QtQuick
import Quickshell

// Dracula-Indigo (Noctalia palette)
Singleton {
    readonly property color bg:        "#171526"
    readonly property color bgAlt:     "#221e38"
    readonly property color fg:        "#ece9f5"
    readonly property color fgDim:     "#bdb7d8"   // lifted from #a9a3c4 for contrast on glass
    readonly property color outline:   "#3a3454"
    readonly property color primary:   "#9973bf"
    readonly property color accent:    "#b1d95b"
    readonly property color warn:      "#f2ae2e"
    readonly property color error:     "#d65a50"
    readonly property color hover:     "#4e2559"

    readonly property string font:     "Iosevka"
    readonly property string iconFont: "Symbols Nerd Font"
    readonly property int fontSize:    13
    readonly property int barHeight:   32
    readonly property int radius:      4
    readonly property string wallpaper: "file:///home/kuwe/Pictures/Wallpapers/wallpaper2.png"

    // ---- "liquid glass" (see Glass.qml) ----
    // Layer surfaces get Hyprland's backdrop blur through the qs-glass layer rule in
    // hyprland.lua (ignore_alpha 0.35): any pixel more opaque than that is blurred behind,
    // so glass fills must stay above 0.35 alpha and backdrops / shadows below it.
    readonly property color glassFill:        Qt.alpha(bg, 0.50)   // bar pill
    readonly property color glassFillStrong:  Qt.alpha(bg, 0.62)   // panels with lots of text
    readonly property color glassInner:       Qt.rgba(1, 1, 1, 0.05)   // nested tiles on glass
    readonly property color glassInnerBorder: Qt.rgba(1, 1, 1, 0.08)
    readonly property color glassHover:       Qt.rgba(1, 1, 1, 0.10)
    readonly property color glassActive:      Qt.alpha(primary, 0.38)
    readonly property color glassEdge:        Qt.rgba(1, 1, 1, 0.14)   // 1px rim
    readonly property color glassEdgeTop:     Qt.rgba(1, 1, 1, 0.34)   // brighter top-left rim
    readonly property color glassSheen:       Qt.rgba(1, 1, 1, 0.09)   // inner gradient, top-left
    readonly property color glassShadow:      Qt.rgba(0, 0, 0, 0.32)
    // full-screen layer backdrops (launcher): below the blur threshold, so not blurred
    readonly property color glassBackdrop:    Qt.rgba(0, 0, 0, 0.22)

    // side panel body: opaque dark fill matched to the mockup
    readonly property color panelFill:        "#121018"

    // ---- control center: liquid glass + spacecraft HUD (SettingsBody.qml) ----
    // Same glass language as the widgets hub: a translucent body (alpha above Hyprland's
    // 0.35 blur threshold, so the desktop behind is blurred), thin white rims and
    // hairlines, and the lime accent kept for instrument values only. Magenta / cyan are
    // reserved for warnings and the few HUD details.
    readonly property color neonMagenta:  "#ff2e88"
    readonly property color neonCyan:     "#2de2e6"
    readonly property color cyberFill:    Qt.rgba(0.075, 0.067, 0.125, 0.56)  // glass body
    readonly property color cyberFillTop: Qt.rgba(0.170, 0.150, 0.240, 0.52)  // its lighter top stop
    readonly property color cyberSheen:   Qt.rgba(1, 1, 1, 0.10)             // light falling in from the top-left
    readonly property color cyberVignette: Qt.rgba(0, 0, 0, 0.15)            // bottom inner shading (thickness)
    readonly property color cyberLip:     Qt.rgba(1, 1, 1, 0.30)             // 1px bright rim along the top edge
    readonly property color cyberInner:   Qt.rgba(1, 1, 1, 0.045)            // inner cards / inputs
    readonly property color cyberInnerHi: Qt.rgba(1, 1, 1, 0.075)            // inner cards on hover
    readonly property color cyberLine:    Qt.rgba(1, 1, 1, 0.09)             // hairlines, idle borders
    readonly property color cyberEdge:    Qt.rgba(1, 1, 1, 0.16)             // 1px glass rim
    readonly property color cyberTop:     Qt.rgba(1, 1, 1, 0.26)             // brighter top rim
    readonly property color cyberGlow:    Qt.rgba(0, 0, 0, 0.36)             // soft drop shadow (< 0.35: not blurred)
    readonly property color cyberSegOff:  Qt.rgba(1, 1, 1, 0.10)             // unlit bar segments
    readonly property color cyberScan:    Qt.rgba(1, 1, 1, 0.022)            // scanlines
    readonly property color cyberGrid:    Qt.rgba(1, 1, 1, 0.055)            // HUD dot grid
    readonly property color hudLine:      Qt.alpha(accent, 0.45)             // HUD brackets / ticks
}
