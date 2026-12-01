import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland
import qs.common

// Hyprland workspaces with their windows; click to switch.
DashCard {
    id: root
    title: "Workspaces"
    glyph: Icons.workspaces

    // existing workspaces plus empty slots so there are always at least 6 to jump to
    readonly property var workspaces: {
        const ws = Hyprland.workspaces.values
            .map(w => ({ id: Globals.wsId(w), name: w.name, toplevels: w.toplevels }))
            .filter(w => w.id > 0 && w.id !== Globals.widgetsWorkspace);
        const max = Math.max(6, ...ws.map(w => w.id));
        const out = [];
        for (let i = 1; i <= max; i++)
            if (i !== Globals.widgetsWorkspace)
            out.push(ws.find(w => w.id === i) ?? { id: i, name: String(i), placeholder: true });
        return out;
    }
    readonly property int openCount: Hyprland.workspaces.values.map(w => Globals.wsId(w)).filter(id => id > 0 && id !== Globals.widgetsWorkspace).length
    readonly property int focusedId: Globals.wsId(Hyprland.focusedWorkspace)

    Connections {
        target: Globals
        function onDashboardOpenChanged() {
            if (Globals.dashboardOpen) { Hyprland.refreshWorkspaces(); Hyprland.refreshToplevels(); }
        }
        function onSidebarOpenChanged() {
            if (Globals.sidebarOpen) { Hyprland.refreshWorkspaces(); Hyprland.refreshToplevels(); }
        }
    }

    function appIcon(tl) {
        const id = tl?.wayland?.appId || tl?.lastIpcObject?.class || "";
        if (!id) return "";
        const e = DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id);
        return Quickshell.iconPath(e?.icon ?? id, true);
    }
    function appName(tl) {
        const id = tl?.wayland?.appId || tl?.lastIpcObject?.class || "";
        const e = id ? (DesktopEntries.byId(id) ?? DesktopEntries.heuristicLookup(id)) : null;
        return e?.name ?? id;
    }

    header: Text {
        text: root.openCount + (root.openCount === 1 ? " workspace open" : " workspaces open")
        color: Theme.fgDim
        font.family: Theme.font
        font.pixelSize: 11
    }

    // tiles stretch to fill the card, and scroll when they don't fit
    Flickable {
        id: flick
        anchors.fill: parent
        clip: true
        contentHeight: grid.height
        boundsBehavior: Flickable.StopAtBounds

        GridLayout {
            id: grid
            width: flick.width
            height: Math.max(flick.height, implicitHeight)
            columns: Math.max(1, Math.min(3, Math.floor((width + 8) / 168)))
            rowSpacing: 8
            columnSpacing: 8

            Repeater {
                model: root.workspaces
                delegate: Rectangle {
                    id: tile
                    required property var modelData
                    readonly property bool focused: modelData.id === root.focusedId
                    readonly property var windows: modelData.toplevels?.values ?? []
                    Layout.fillWidth: true
                    Layout.preferredWidth: 100
                    Layout.fillHeight: true
                    Layout.preferredHeight: 100
                    Layout.minimumHeight: tileCol.implicitHeight + 20
                    implicitHeight: tileCol.implicitHeight + 20
                    clip: true
                    opacity: modelData.placeholder && !tileArea.containsMouse ? 0.5 : 1
                    radius: Theme.radius
                    color: tileArea.containsMouse ? Theme.hover : Qt.alpha(Theme.bg, 0.6)
                    border.width: 1
                    border.color: focused ? Theme.accent : (tileArea.containsMouse ? Theme.primary : Theme.outline)
                    Behavior on color { ColorAnimation { duration: 100 } }

                    MouseArea {
                        id: tileArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            // Hyprland 0.57 Lua dispatch syntax
                            Hyprland.dispatch(`hl.dsp.focus({workspace=${tile.modelData.id}})`);
                        }
                    }

                    ColumnLayout {
                        id: tileCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: tile.modelData.name
                                color: tile.focused ? Theme.accent : Theme.fg
                                font.family: Theme.font
                                font.pixelSize: 22
                                font.bold: true
                            }
                            Item { Layout.fillWidth: true }
                            Rectangle {
                                visible: tile.focused
                                implicitWidth: curText.implicitWidth + 10
                                implicitHeight: 18
                                radius: Theme.radius
                                color: Theme.accent
                                Text {
                                    id: curText
                                    anchors.centerIn: parent
                                    text: "current"
                                    color: Theme.bg
                                    font.family: Theme.font
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                            Text {
                                visible: !tile.modelData.placeholder
                                text: tile.windows.length + (tile.windows.length === 1 ? " window" : " windows")
                                color: Theme.fgDim
                                font.family: Theme.font
                                font.pixelSize: 11
                            }
                        }

                        Repeater {
                            model: tile.windows.slice(0, 5)
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8
                                IconImage {
                                    implicitSize: 16
                                    source: root.appIcon(modelData)
                                    visible: source != ""
                                }
                                Text {
                                    visible: root.appIcon(modelData) === ""
                                    text: Icons.app
                                    color: Theme.fgDim
                                    font.family: Theme.iconFont
                                    font.pixelSize: 14
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title || root.appName(modelData)
                                    color: modelData.activated ? Theme.fg : Theme.fgDim
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSize - 1
                                    elide: Text.ElideRight
                                }
                            }
                        }
                        Text {
                            visible: tile.windows.length > 5
                            text: "+" + (tile.windows.length - 5) + " more"
                            color: Theme.fgDim
                            font.family: Theme.font
                            font.pixelSize: 11
                        }
                        Text {
                            visible: tile.windows.length === 0
                            text: "empty"
                            color: Qt.alpha(Theme.fgDim, 0.6)
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 1
                            font.italic: true
                        }
                    }
                }
            }
        }
    }
}
