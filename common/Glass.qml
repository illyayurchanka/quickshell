import QtQuick
import QtQuick.Effects

// "Liquid glass" surface: soft shadow, translucent tinted fill, an optional backdrop
// (e.g. DashCard's blurred wallpaper), inner sheen (light from the top-left) and a 1px
// rim that is brighter along the top and left edges. No shaders beyond the cheap
// RectangularShadow (SDF, cached), so it is fine for many instances.
//
// Use it as the bottom layer of a panel:  Glass { anchors.fill: parent; z: -1 }
// and give the panel itself color: "transparent" / no border.
Item {
    id: g
    property real radius: Theme.radius
    property color fill: Theme.glassFill
    property color tint: "transparent"          // hover / active overlay
    property color edge: Theme.glassEdge
    property color edgeTop: Theme.glassEdgeTop
    property color sheen: Theme.glassSheen
    property bool shadow: true
    property real shadowBlur: 14
    property alias backdrop: backdropSlot.data   // drawn above the shadow, below the fill

    RectangularShadow {
        visible: g.shadow
        anchors.fill: parent
        offset.y: 3
        radius: g.radius
        blur: g.shadowBlur
        color: Theme.glassShadow
        cached: true
    }

    Item { id: backdropSlot; anchors.fill: parent }

    Rectangle {           // tinted fill
        anchors.fill: parent
        radius: g.radius
        color: g.fill
    }
    Rectangle {           // hover / active
        anchors.fill: parent
        radius: g.radius
        color: g.tint
        visible: g.tint.a > 0
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    Rectangle {           // sheen, vertical falloff
        anchors.fill: parent
        radius: g.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: g.sheen }
            GradientStop { position: Math.min(0.6, 90 / Math.max(1, g.height)); color: "transparent" }
        }
    }
    Rectangle {           // sheen, horizontal falloff (together: brightest top-left)
        anchors.fill: parent
        radius: g.radius
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.alpha(g.sheen, g.sheen.a * 0.6) }
            GradientStop { position: Math.min(0.6, 160 / Math.max(1, g.width)); color: "transparent" }
        }
    }
    Rectangle {           // rim
        anchors.fill: parent
        radius: g.radius
        color: "transparent"
        border.width: 1
        border.color: g.edge
    }
    Rectangle {           // top highlight, fading out to the right
        x: g.radius * 0.5
        width: parent.width - g.radius
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: g.edgeTop }
            GradientStop { position: 0.55; color: Qt.alpha(g.edgeTop, g.edgeTop.a * 0.55) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
    Rectangle {           // left highlight, fading out downwards
        y: g.radius * 0.5
        height: Math.min(parent.height - g.radius, 120)
        width: 1
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(g.edgeTop, g.edgeTop.a * 0.7) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
}
