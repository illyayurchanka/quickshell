import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services

// Big clock, date and a month calendar (Monday first, ISO week numbers). Clicking a day
// opens its Logseq to-dos in the sidebar's stage (DashState.openTodo); the selected day is outlined
// and days with tasks get a dot (LogseqTodo.monthDays).
DashCard {
    id: root

    // calendar-only variant (SidePanel.qml): hides the big clock and the date line
    property bool clockless: false

    SystemClock { id: clock; precision: SystemClock.Seconds; enabled: Globals.sidebarOpen }

    readonly property date today: clock.date
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth()

    function resetView() {
        viewYear = today.getFullYear();
        viewMonth = today.getMonth();
    }
    function shift(d) {
        const m = viewMonth + d;
        viewYear += Math.floor(m / 12);
        viewMonth = ((m % 12) + 12) % 12;
    }
    function isoWeek(d) {
        const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        const day = t.getUTCDay() || 7;
        t.setUTCDate(t.getUTCDate() + 4 - day);
        const y0 = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
        return Math.ceil(((t - y0) / 86400000 + 1) / 7);
    }
    // 6 weeks x 7 days, starting on the Monday on/before the 1st
    readonly property var days: {
        const first = new Date(viewYear, viewMonth, 1);
        const offset = (first.getDay() + 6) % 7;
        const out = [];
        for (let i = 0; i < 42; i++) out.push(new Date(viewYear, viewMonth, 1 - offset + i));
        return out;
    }

    // "YYYY-MM" of the month on screen: fetch its task days for the dots
    readonly property string monthKey: `${viewYear}-${String(viewMonth + 1).padStart(2, 0)}`
    onMonthKeyChanged: if (Globals.sidebarOpen) LogseqTodo.loadMonth(monthKey, false)
    Component.onCompleted: if (Globals.sidebarOpen) LogseqTodo.loadMonth(monthKey, true)

    Connections {
        target: Globals
        function onSidebarOpenChanged() {
            if (!Globals.sidebarOpen) return;
            root.resetView();
            LogseqTodo.loadMonth(root.monthKey, true);
        }
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        spacing: 0
        clip: true
        // the calendar only when there's room for it; week numbers only when wide enough
        readonly property bool showCal: root.clockless || height - timeRow.implicitHeight - dateText.implicitHeight >= 215
        readonly property bool showWeeks: width >= 240

        // ---- time ----
        RowLayout {
            id: timeRow
            visible: !root.clockless
            spacing: 6
            Text {
                text: Qt.formatDateTime(root.today, "HH:mm")
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: 64
                font.bold: true
                font.letterSpacing: -2
            }
            Text {
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: 12
                text: Qt.formatDateTime(root.today, "ss")
                color: Theme.primary
                font.family: Theme.font
                font.pixelSize: 20
                font.bold: true
            }
        }
        Text {
            id: dateText
            visible: !root.clockless
            Layout.topMargin: -4
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: Qt.formatDateTime(root.today, "dddd, d MMMM yyyy")
            color: Theme.fgDim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize + 2
        }

        Rectangle {
            visible: !root.clockless && col.showCal
            Layout.fillWidth: true
            Layout.topMargin: 16
            Layout.bottomMargin: 12
            implicitHeight: 1
            color: Theme.outline
        }

        // ---- month header ----
        RowLayout {
            visible: col.showCal
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: Qt.formatDate(new Date(root.viewYear, root.viewMonth, 1), "MMMM yyyy")
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize + 1
                font.bold: true
                MouseArea { anchors.fill: parent; onClicked: root.resetView() }
            }
            Repeater {
                model: [{ g: Icons.chevLeft, d: -1 }, { g: Icons.chevRight, d: 1 }]
                delegate: Rectangle {
                    required property var modelData
                    implicitWidth: 26
                    implicitHeight: 26
                    radius: Theme.radius
                    color: navArea.containsMouse ? Theme.hover : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: modelData.g
                        color: Theme.fg
                        font.family: Theme.iconFont
                        font.pixelSize: 16
                    }
                    MouseArea {
                        id: navArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.shift(modelData.d)
                    }
                }
            }
        }

        // ---- grid ----
        GridLayout {
            visible: col.showCal
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 8
            columns: 8
            rowSpacing: 2
            columnSpacing: 2

            Text {   // corner above the week numbers
                text: "wk"
                visible: col.showWeeks
                color: Qt.alpha(Theme.fgDim, 0.5)
                font.family: Theme.font
                font.pixelSize: 10
                Layout.row: 0
                Layout.column: 0
                Layout.preferredWidth: 22
                horizontalAlignment: Text.AlignHCenter
            }
            Repeater {
                model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                delegate: Text {
                    required property string modelData
                    required property int index
                    Layout.row: 0
                    Layout.column: index + 1
                    Layout.fillWidth: true
                    Layout.preferredWidth: 30
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData
                    color: index >= 5 ? Theme.primary : Theme.fgDim
                    font.family: Theme.font
                    font.pixelSize: 11
                    font.bold: true
                }
            }

            Repeater {
                model: 6
                delegate: Item {
                    required property int index
                    readonly property int row: index
                    Layout.row: row + 1
                    Layout.column: 0
                    visible: col.showWeeks
                    Layout.preferredWidth: 22
                    Layout.fillHeight: true
                    Layout.preferredHeight: 30
                    Layout.minimumHeight: 20
                    Layout.maximumHeight: 44
                    Text {
                        anchors.centerIn: parent
                        text: root.isoWeek(root.days[parent.row * 7])
                        color: Qt.alpha(Theme.fgDim, 0.5)
                        font.family: Theme.font
                        font.pixelSize: 10
                    }
                }
            }

            Repeater {
                model: root.days
                delegate: Rectangle {
                    id: dayCell
                    required property var modelData
                    required property int index
                    readonly property bool inMonth: modelData.getMonth() === root.viewMonth
                    readonly property bool isToday: modelData.toDateString() === root.today.toDateString()
                    readonly property string iso: DashState.iso(modelData)
                    readonly property bool selected: DashState.mode === "todo" && DashState.todoDate === iso
                    readonly property var tasks: inMonth ? (LogseqTodo.monthDays[iso] ?? null) : null
                    Layout.row: Math.floor(index / 7) + 1
                    Layout.column: index % 7 + 1
                    Layout.fillWidth: true
                    Layout.preferredWidth: 30
                    Layout.fillHeight: true
                    Layout.preferredHeight: 30
                    Layout.minimumHeight: 20
                    Layout.maximumHeight: 44
                    radius: Theme.radius
                    color: isToday ? Theme.accent
                         : selected ? Theme.glassActive
                         : (dayArea.containsMouse ? Theme.hover : "transparent")
                    border.width: selected ? (isToday ? 2 : 1) : 0
                    border.color: isToday ? Theme.primary : Qt.alpha(Theme.primary, 0.9)
                    MouseArea {
                        id: dayArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: DashState.openTodo(dayCell.modelData)
                    }
                    // Logseq tasks on this day: filled = open ones left, hollow = all done
                    Rectangle {
                        visible: dayCell.tasks !== null && dayCell.tasks.total > 0
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                        width: 4
                        height: 4
                        radius: Theme.radius
                        readonly property color c: dayCell.isToday ? Theme.bg : Theme.primary
                        color: (dayCell.tasks?.open ?? 0) > 0 ? c : "transparent"
                        border.width: 1
                        border.color: c
                    }
                    Text {
                        anchors.centerIn: parent
                        text: modelData.getDate()
                        color: parent.isToday ? Theme.bg
                             : !parent.inMonth ? Qt.alpha(Theme.fgDim, 0.35)
                             : (index % 7 >= 5 ? Theme.primary : Theme.fg)
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                        font.bold: parent.isToday
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }   // takes what the calendar doesn't use
    }
}
