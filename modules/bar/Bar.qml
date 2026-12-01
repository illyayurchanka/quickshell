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

    BarPill {
        id: pill
        x: 8
        y: 6
    }

    // only the pill takes input; Region tracks the item's geometry, so the mask follows the
    // pill's animated width. The rest of the strip is click-through.
    mask: Region { item: pill }
}
