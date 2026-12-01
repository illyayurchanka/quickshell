import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.common

// MPRIS media player (Cider, browsers, mpv, ...) with a player switcher.
DashCard {
    id: root
    title: "Now playing"
    glyph: Icons.musicNote

    readonly property var players: Mpris.players.values.filter(p => !p.dbusName.includes("playerctld"))
    property string chosen: ""      // dbusName picked in the switcher
    readonly property var player: players.find(p => p.dbusName === chosen)
                               ?? players.find(p => p.isPlaying) ?? players[0] ?? null
    readonly property string art: player?.trackArtUrl ?? ""
    // live streams report absurd lengths: treat > 1 day as unknown
    readonly property bool hasLength: (player?.lengthSupported ?? false) && player.length > 0 && player.length < 86400

    function fmt(s) {
        if (!isFinite(s) || s < 0) s = 0;
        s = Math.floor(s);
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
        return (h > 0 ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(sec).padStart(2, "0");
    }

    // Jump to the player's window. Chromium-style names carry the pid
    // (org.mpris.MediaPlayer2.chromium.instance224877); otherwise AppFocus resolves the
    // bus name's owner pid, then falls back to desktop entry / identity vs window class.
    function focusPlayer() {
        const p = root.player;
        if (!p) return;
        if (p.canRaise) p.raise();   // may un-hide a tray-only player; not relied upon
        const m = p.dbusName.match(/\.instance(\d+)$/);
        AppFocus.focusApp({
            pid: m ? Number(m[1]) : 0,
            busName: m ? "" : p.dbusName,
            desktopEntry: p.desktopEntry,
            appName: p.identity,
            cls: p.dbusName.replace(/^org\.mpris\.MediaPlayer2\./, "").replace(/\.instance\d+$/, "")
        });
    }
    // hovering the artwork or the track info (the click-to-jump area)
    readonly property bool jumpHovered: artArea.containsMouse || infoArea.containsMouse

    // MPRIS position isn't pushed; poll it while visible and playing
    Timer {
        interval: 1000
        repeat: true
        running: Globals.widgetsVisible && (root.player?.isPlaying ?? false)
        triggeredOnStart: true
        onTriggered: root.player?.positionChanged()
    }

    // player switcher
    header: Repeater {
        model: root.players.length > 1 ? root.players : []
        delegate: Rectangle {
            required property var modelData
            readonly property bool current: modelData === root.player
            implicitWidth: chipText.implicitWidth + 16
            implicitHeight: 22
            radius: Theme.radius
            color: current ? Theme.primary : (chipArea.containsMouse ? Theme.hover : "transparent")
            border.width: 1
            border.color: current ? Theme.primary : Theme.outline
            Text {
                id: chipText
                anchors.centerIn: parent
                text: (modelData.isPlaying ? Icons.play + " " : "") + (modelData.identity || modelData.dbusName.split(".").pop())
                color: parent.current ? Theme.bg : Theme.fgDim
                font.family: Theme.font
                font.pixelSize: 11
            }
            MouseArea {
                id: chipArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.chosen = modelData.dbusName
            }
        }
    }

    // blurred artwork backdrop
    // in the unified dashboard it is a soft, square tint inside the shared block, not a tile
    background: ClippingRectangle {
        anchors { fill: parent; margins: Globals.dashUnified ? 0 : 1 }
        radius: Globals.dashUnified ? 0 : Theme.radius
        color: "transparent"
        opacity: Globals.dashUnified ? 0.5 : 1
        visible: root.player !== null && bgArt.status === Image.Ready
        Image {
            id: bgArt
            anchors.fill: parent
            source: root.art
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(128, 128)
            asynchronous: true
            layer.enabled: Globals.widgetsVisible && status === Image.Ready
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: 1.0
                blurMax: 64
                saturation: 0.2
            }
        }
        Rectangle { anchors.fill: parent; color: Qt.alpha(Theme.bgAlt, 0.78) }
    }

    // ---------------- empty state ----------------
    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, parent.width)
        visible: root.player === null
        spacing: 6
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: Icons.musicOff
            color: Theme.outline
            font.family: Theme.iconFont
            font.pixelSize: 48
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: "Nothing playing"
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontSize + 2
            font.bold: true
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: "Start something in Cider"
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
        }
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            implicitWidth: openText.implicitWidth + 24
            implicitHeight: 28
            radius: Theme.radius
            color: openArea.containsMouse ? Theme.primary : Theme.hover
            Text {
                id: openText
                anchors.centerIn: parent
                text: "Open Cider"
                color: openArea.containsMouse ? Theme.bg : Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize - 1
            }
            MouseArea {
                id: openArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const e = DesktopEntries.heuristicLookup("Cider");
                    // leave the widgets workspace first so Cider opens on a normal one
                    Globals.dashboardRequest("close");
                    if (e) e.execute(); else Quickshell.execDetached(["Cider"]);
                }
            }
        }
    }

    // ---------------- player ----------------
    RowLayout {
        anchors.fill: parent
        visible: root.player !== null
        spacing: width < 360 ? 12 : 18
        clip: true

        ClippingRectangle {
            // square, follows the card: up to 40% of the width, never taller than the body
            Layout.preferredWidth: Math.max(0, Math.min(parent.height, parent.width * 0.4, 320))
            Layout.preferredHeight: Layout.preferredWidth
            Layout.alignment: Qt.AlignVCenter
            radius: Theme.radius
            color: Theme.hover
            Text {
                anchors.centerIn: parent
                visible: artImg.status !== Image.Ready
                text: Icons.musicNote
                color: Theme.fgDim
                font.family: Theme.iconFont
                font.pixelSize: 48
            }
            Image {
                id: artImg
                anchors.fill: parent
                source: root.art
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(336, 336)
                asynchronous: true
            }
            // hover: dim + "open" glyph, click jumps to the player window
            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(Theme.bg, 0.45)
                opacity: root.jumpHovered ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 100 } }
                Text {
                    anchors.centerIn: parent
                    text: Icons.openInNew
                    color: Theme.fg
                    font.family: Theme.iconFont
                    font.pixelSize: 32
                }
            }
            MouseArea {
                id: artArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.focusPlayer()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            // track info: click jumps to the player window
            Item {
                Layout.fillWidth: true
                implicitHeight: info.implicitHeight
                ColumnLayout {
                    id: info
                    anchors { left: parent.left; right: parent.right; top: parent.top }
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: root.player?.trackTitle || "Unknown title"
                        color: root.jumpHovered ? Theme.primary : Theme.fg
                        font.family: Theme.font
                        font.pixelSize: 20
                        font.underline: root.jumpHovered
                        font.bold: true
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.player?.trackArtist || root.player?.identity || ""
                        color: Theme.primary
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize + 1
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: root.player?.trackAlbum ?? ""
                        color: Theme.fgDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        elide: Text.ElideRight
                    }
                }
                MouseArea {
                    id: infoArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.focusPlayer()
                }
            }

            // progress
            Item {
                Layout.fillWidth: true
                Layout.topMargin: 14
                implicitHeight: 12
                visible: root.hasLength
                readonly property real frac: root.player && root.player.length > 0
                    ? Math.max(0, Math.min(1, root.player.position / root.player.length)) : 0

                Rectangle {
                    id: track
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    height: seekArea.containsMouse ? 6 : 4
                    radius: Theme.radius
                    color: Theme.outline
                    Rectangle {
                        width: parent.width * parent.parent.frac
                        height: parent.height
                        radius: Theme.radius
                        color: Theme.accent
                    }
                }
                MouseArea {
                    id: seekArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.player?.canSeek ?? false
                    cursorShape: Qt.PointingHandCursor
                    onClicked: m => root.player.position = (m.x / width) * root.player.length
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: root.hasLength
                Text {
                    text: root.fmt(root.player?.position ?? 0)
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: 11
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.fmt(root.player?.length ?? 0)
                    color: Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: 11
                }
            }

            // controls
            RowLayout {
                Layout.topMargin: 8
                spacing: 8
                Repeater {
                    model: [
                        { g: Icons.prev, act: "prev", big: false },
                        { g: root.player?.isPlaying ? Icons.pause : Icons.play, act: "toggle", big: true },
                        { g: Icons.next, act: "next", big: false }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool ok: modelData.act === "prev" ? (root.player?.canGoPrevious ?? false)
                                                 : modelData.act === "next" ? (root.player?.canGoNext ?? false)
                                                 : (root.player?.canTogglePlaying ?? false)
                        implicitWidth: modelData.big ? 48 : 38
                        implicitHeight: 38
                        radius: Theme.radius
                        opacity: ok ? 1 : 0.4
                        color: modelData.big ? (ctlArea.containsMouse ? Qt.lighter(Theme.accent, 1.1) : Theme.accent)
                                             : (ctlArea.containsMouse ? Theme.hover : "transparent")
                        Text {
                            anchors.centerIn: parent
                            text: modelData.g
                            color: modelData.big ? Theme.bg : Theme.fg
                            font.family: Theme.iconFont
                            font.pixelSize: modelData.big ? 22 : 20
                        }
                        MouseArea {
                            id: ctlArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: parent.ok
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const p = root.player;
                                if (modelData.act === "prev") p.previous();
                                else if (modelData.act === "next") p.next();
                                else p.togglePlaying();
                            }
                        }
                    }
                }
            }
        }
    }
}
