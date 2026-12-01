import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.common

// Minimal floating bar: one glass pill at the top left (BarPill.qml), drawn over the
// windows (no reserved space).
PanelWindow {
    id: bar
    required property var modelData
    screen: modelData

    anchors { top: true; left: true; right: true }
    // a bit taller than the bar so the pill's drop shadow isn't cut off; input is masked
    // to the pill anyway (see `mask` below)
    implicitHeight: Theme.barHeight + 14
    // Overlays windows instead of reserving space: the surface is transparent and only
    // the pill takes input, so windows use the full height.
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "qs-bar"
    color: "transparent"

    // invisible hover zone in the top-left corner: the pill is hidden until the pointer gets
    // near it (or it is opened by F12 / the touchpad swipe / the panels, see BarPill)
    Item {
        id: hotZone
        width: pill.x + pill.collapsedWidth + 36
        height: bar.implicitHeight
        HoverHandler { id: hotHover }
    }

    BarPill {
        id: pill
        x: 8
        y: 6
        near: hotHover.hovered
    }

    // only the hover zone and the pill take input; Region tracks the items' geometry, so the
    // mask follows the pill's animated width. The rest of the strip is click-through.
    mask: Region {
        item: hotZone
        Region { item: pill }
    }
}
