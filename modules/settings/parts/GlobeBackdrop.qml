import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import Quickshell.Services.Pipewire
import "../../../assets/ascii-cat.js" as AsciiCat
import qs.common
import "geo3d.js" as Geo

// faint green-gray wireframe globe behind the whole panel (as on nousresearch.com);
// centred on the coin and locked to its orientation; scroll anywhere on the panel spins both
ClippingRectangle {   // clipped to the panel's rounded shape
    id: gb
    required property Item body   // the SettingsBody this sits in
    color: "transparent"
    radius: Theme.radius
    readonly property real f: r * 3
    // follows the coin's turns at body.globeSpeed (slower than the coin)
    readonly property var orient: body.globeRot
    // centred on the coin (falls back to the panel centre)
    readonly property point c: {
        const p = body.coinCenter;
        if (p.x < 0) return Qt.point(gb.width / 2, gb.height / 2);
        return gb.mapFromItem(body, p.x, p.y);
    }
    // radius reaches the farthest panel corner from the coin, so the globe covers the whole panel
    readonly property real r: Math.max(1, Math.hypot(Math.max(gb.c.x, gb.width - gb.c.x),
                                                     Math.max(gb.c.y, gb.height - gb.c.y)) * 1.04)
    readonly property color line: Qt.rgba(0.62, 0.74, 0.50, 0.17)

    WheelHandler {
        onWheel: e => {
            const steps = e.angleDelta.y !== 0 ? e.angleDelta.y / 120 : e.pixelDelta.y / 40;
            body.globeScrolled(steps);
        }
    }

    Repeater {   // meridians
        model: 6
        delegate: Rectangle {
            required property int index
            x: gb.c.x - gb.r; y: gb.c.y - gb.r
            width: 2 * gb.r; height: width
            radius: gb.r
            antialiasing: true
            color: "transparent"
            border.width: 1
            border.color: gb.line
            transform: Matrix4x4 { matrix: Geo.proj(2 * gb.r, Geo.mul3(gb.orient, Geo.rotY(index * 30)), [0, 0, 0], Geo.ident3, gb.f) }
        }
    }
    Repeater {   // parallels
        model: [-60, -30, 0, 30, 60]
        delegate: Rectangle {
            required property var modelData
            readonly property real rr: gb.r * Math.cos(modelData * Math.PI / 180)
            x: gb.c.x - rr; y: gb.c.y - rr
            width: 2 * rr; height: width
            radius: rr
            antialiasing: true
            color: "transparent"
            border.width: 1
            border.color: gb.line
            transform: Matrix4x4 { matrix: Geo.proj(2 * rr, gb.orient, [0, -gb.r * Math.sin(modelData * Math.PI / 180), 0], Geo.rotX(90), gb.f) }
        }
    }
    // crosshair through the centre
    Rectangle { x: gb.c.x; width: 1; height: parent.height; color: gb.line }
    Rectangle { y: gb.c.y; height: 1; width: parent.width; color: gb.line }
}
