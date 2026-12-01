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

// Nous Research seal (nousresearch.com nous-stamp) as a 3D coin: dark body, white rim made
// of stacked discs, white seal on both faces, perspective + a sheen that tracks the angle.
// Idles in a slow spin; drag in any direction to tumble it about any axis, it coasts back to idle.
Item {
    id: nt
    required property Item body   // the SettingsBody this sits in
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumHeight: 80
    // fixed white ring around the coin (as on nousresearch.com); the coin sits inside it
    readonly property real ring: Math.min(nt.width, nt.height) - 6   // fills the free space
    readonly property real coin: nt.ring * 0.8
    readonly property real thick: Math.max(8, nt.coin * 0.12)
    readonly property int rimLayers: 22
    readonly property real idleSpeed: 0.6      // deg per tick
    // orientation as a row-major 3x3 rotation matrix; trackball-style: drag in any
    // direction to turn it about the axis perpendicular to the drag
    property var rot: [1,0,0, 0,1,0, 0,0,1]
    property real velX: 0                      // deg per tick about the screen X axis
    property real velY: idleSpeed              // deg per tick about the screen Y axis
    property bool dragging: false
    property point last: Qt.point(0, 0)

    // face normal in screen space = third column of rot
    readonly property real nX: rot[2]
    readonly property real nY: rot[5]
    readonly property real nZ: rot[8]
    readonly property real edgeOn: Math.sqrt(Math.max(0, 1 - nZ * nZ))
    readonly property bool frontVisible: nZ >= 0

    // turn by ax degrees about screen X and ay about screen Y (applied in screen space);
    // the backdrop globe follows at body.globeSpeed
    function turn(ax, ay) {
        nt.rot = Geo.turn(nt.rot, ax, ay);
        body.globeRot = Geo.turn(body.globeRot, ax * body.globeSpeed, ay * body.globeSpeed);
    }

    // screen matrix for a disc at depth d (+ = toward viewer before rotating), optionally mirrored
    function mat(d, mirror) { return Geo.proj(nt.coin, nt.rot, [0, 0, d], mirror ? Geo.mirrorX3 : Geo.ident3, 900) }
    onRotChanged: body.coinRot = nt.rot
    function publishCenter() {
        const p = nt.mapToItem(body, nt.width / 2, nt.height / 2);
        if (Math.abs(p.x - body.coinCenter.x) > 0.5 || Math.abs(p.y - body.coinCenter.y) > 0.5) body.coinCenter = p;
    }
    onWidthChanged: publishCenter()
    onHeightChanged: publishCenter()
    onVisibleChanged: publishCenter()

    Connections {
        target: body
        function onGlobeScrolled(steps) { nt.velY += steps * 3; }
        function onCoinKey(key) {
            if (key === Qt.Key_Left) nt.velY -= 4;
            else if (key === Qt.Key_Right) nt.velY += 4;
            else if (key === Qt.Key_Up) nt.velX += 4;
            else if (key === Qt.Key_Down) nt.velX -= 4;
            else if (key === Qt.Key_Home) { nt.rot = Geo.ident3; body.globeRot = Geo.ident3; nt.velX = 0; nt.velY = 0; }
        }
    }

    // once per rendered frame (in step with the display); speeds are per 60 Hz tick, so
    // scale by the real frame time to keep the same motion at any refresh rate
    // capped at ~60 updates/s: on a 120 Hz screen every frame would double the redraws for
    // no visible gain
    FrameAnimation {
        property real acc: 0
        running: nt.visible && body.active
        onTriggered: {
            acc += frameTime;
            if (acc < 1 / 62) return;
            const dt = acc;
            acc = 0;
            nt.publishCenter();   // cheap; catches layout moves (page switches, resizes)
            if (nt.dragging) return;
            const k = Math.min(4, dt * 60);
            nt.velX += (0 - nt.velX) * 0.025 * k;         // friction back to idle
            nt.velY += (nt.idleSpeed - nt.velY) * 0.025 * k;
            nt.turn(nt.velX * k, nt.velY * k);
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: nt.ring; height: nt.ring
        radius: width / 2
        antialiasing: true
        color: "transparent"
        border.width: 1.5
        border.color: Qt.rgba(1, 1, 1, 0.9)
    }

    Item {
        id: stage
        anchors.centerIn: parent
        width: nt.coin; height: nt.coin

        // rim: stacked discs from back to front face, brightest mid-edge so it reads rounded
        Repeater {
            model: nt.rimLayers
            delegate: Rectangle {
                required property int index
                readonly property real depth: -nt.thick / 2 + nt.thick * (index + 0.5) / nt.rimLayers
                width: nt.coin; height: nt.coin
                radius: width / 2
                antialiasing: true
                z: depth * nt.nZ
                readonly property real bulge: 1 - Math.abs(index / (nt.rimLayers - 1) * 2 - 1)
                color: Qt.darker("#f4f3ff", 1.28 - 0.2 * bulge - 0.12 * nt.edgeOn)
                transform: Matrix4x4 { matrix: nt.mat(depth, false) }
            }
        }

        // front face
        Item {
            width: nt.coin; height: nt.coin
            visible: nt.frontVisible
            z: 1000
            transform: Matrix4x4 { matrix: nt.mat(nt.thick / 2, false) }
            Rectangle { anchors.fill: parent; radius: width / 2; antialiasing: true; color: "#0f0f24" }
            Image {
                anchors.fill: parent
                sourceSize: Qt.size(Math.ceil(nt.coin * 1.5), Math.ceil(nt.coin * 1.5))
                source: Quickshell.shellPath("assets/nous-stamp.svg")
                fillMode: Image.PreserveAspectFit
                smooth: true; mipmap: true
            }
            Rectangle {   // sheen sliding across as it turns
                anchors.fill: parent
                radius: width / 2
                antialiasing: true
                readonly property real p: 0.5 - 0.6 * nt.nX
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: Math.max(0, parent.p - 0.28); color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: Math.min(1, Math.max(0, parent.p)); color: Qt.rgba(0.8, 0.82, 1, 0.12) }
                    GradientStop { position: Math.min(1, parent.p + 0.28); color: Qt.rgba(1, 1, 1, 0) }
                }
            }
        }
        // back face (pre-mirrored so the seal reads correctly from behind)
        Item {
            width: nt.coin; height: nt.coin
            visible: !nt.frontVisible
            z: 1000
            transform: Matrix4x4 { matrix: nt.mat(-nt.thick / 2, true) }
            Rectangle { anchors.fill: parent; radius: width / 2; antialiasing: true; color: "#0f0f24" }
            Image {
                anchors.fill: parent
                sourceSize: Qt.size(Math.ceil(nt.coin * 1.5), Math.ceil(nt.coin * 1.5))
                source: Quickshell.shellPath("assets/nous-stamp.svg")
                fillMode: Image.PreserveAspectFit
                smooth: true; mipmap: true
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                antialiasing: true
                readonly property real p: 0.5 + 0.6 * nt.nX
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: Math.max(0, parent.p - 0.28); color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: Math.min(1, Math.max(0, parent.p)); color: Qt.rgba(0.8, 0.82, 1, 0.12) }
                    GradientStop { position: Math.min(1, parent.p + 0.28); color: Qt.rgba(1, 1, 1, 0) }
                }
            }
        }
    }

    // green sphere: great circles fixed to the coin, so they tumble with it (drawn over the face)
    Item {
        id: orbits
        anchors.centerIn: parent
        width: nt.coin * 1.14; height: width
        z: 2000
        Repeater {
            model: [ Geo.rotX(90), Geo.rotY(90), Geo.mul3(Geo.rotZ(45), Geo.rotX(90)), Geo.mul3(Geo.rotZ(-45), Geo.rotX(90)) ]
            delegate: Rectangle {
                required property var modelData
                width: orbits.width; height: orbits.height
                radius: width / 2
                antialiasing: true
                color: "transparent"
                border.width: 1.2
                border.color: Qt.alpha(Theme.accent, 0.5)
                transform: Matrix4x4 { matrix: Geo.proj(orbits.width, nt.rot, [0, 0, 0], modelData, 900) }
            }
        }
    }

    MouseArea {
        anchors.centerIn: parent
        width: nt.coin; height: nt.coin
        z: 3000
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: m => { nt.dragging = true; nt.last = Qt.point(m.x, m.y); nt.velX = 0; nt.velY = 0; }
        onPositionChanged: m => {
            const dx = (m.x - nt.last.x) * 0.9, dy = (m.y - nt.last.y) * 0.9;
            nt.last = Qt.point(m.x, m.y);
            nt.turn(-dy, dx);                          // drag down tips the top toward you
            nt.velX = nt.velX * 0.5 - dy * 0.5;
            nt.velY = nt.velY * 0.5 + dx * 0.5;
        }
        onReleased: nt.dragging = false
        onCanceled: nt.dragging = false
    }
}
