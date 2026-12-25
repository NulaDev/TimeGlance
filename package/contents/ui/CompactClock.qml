import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

MouseArea {
    id: compact
    property var app

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    // 0 = two lines, 1 = one line, 2 = time only
    readonly property int mode: vertical && app.cfg.panelLayout === 1 ? 0 : app.cfg.panelLayout
    readonly property string timeText: app.formatTime(app.now, app.cfg.showSeconds)
    readonly property string dateText: mode === 2 ? "" : app.panelDateText(app.now)
    readonly property bool showDate: dateText.length > 0
    readonly property bool soon: {
        var e = app.nextEvent;
        return !!e && e.start.getTime() - app.now.getTime() < 15 * 60000;
    }

    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    Accessible.role: Accessible.Button
    Accessible.name: app.toolTipMainText
    onClicked: mouse => {
        if (mouse.button === Qt.MiddleButton) app.openGoogle(app.now);
        else app.expanded = !app.expanded;
    }

    readonly property real thickness: vertical ? width : height
    readonly property real timePx: vertical
        ? Math.max(9, Math.min(width / Math.max(4, timeText.length * 0.62), 22))
        : Math.max(9, height * (mode === 0 && showDate ? 0.46 : 0.58))
    readonly property real datePx: mode === 1 ? timePx * 0.8 : Math.max(8, timePx * 0.62)

    Layout.minimumWidth: vertical ? 0 : content.implicitWidth + Kirigami.Units.largeSpacing * 2
    Layout.preferredWidth: Layout.minimumWidth
    Layout.minimumHeight: vertical ? content.implicitHeight + Kirigami.Units.smallSpacing * 2 : 0

    // hover glow
    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: 6
        color: Kirigami.Theme.textColor
        opacity: compact.containsMouse || compact.app.expanded ? 0.08 : 0
        Behavior on opacity { NumberAnimation { duration: compact.app.dur } }
    }

    GridLayout {
        id: content
        anchors.centerIn: parent
        flow: compact.mode === 1 ? GridLayout.LeftToRight : GridLayout.TopToBottom
        rows: compact.mode === 1 ? 1 : 2
        columns: compact.mode === 1 ? 3 : 1
        rowSpacing: -Math.round(compact.timePx * 0.1)
        columnSpacing: Math.round(compact.timePx * 0.35)

        RollingText {
            Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
            text: compact.timeText
            color: Kirigami.Theme.textColor
            duration: compact.app.anim ? Kirigami.Units.longDuration * 1.4 : 0
            font.pixelSize: compact.timePx
            font.weight: compact.app.cfg.boldTime ? Font.DemiBold : Font.Normal
            font.features: { "tnum": 1 }
        }
        Rectangle {          // separator for one-line layout
            visible: compact.mode === 1 && compact.showDate
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 1
            implicitHeight: compact.timePx * 0.8
            color: Kirigami.Theme.textColor
            opacity: 0.3
        }
        Text {
            id: dateT
            visible: compact.showDate
            Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
            text: compact.dateText
            color: Kirigami.Theme.textColor
            opacity: 0.75
            font.pixelSize: compact.datePx
            renderType: Text.QtRendering
            Behavior on text {
                enabled: compact.app.anim
                SequentialAnimation {
                    NumberAnimation { target: dateT; property: "opacity"; to: 0; duration: compact.app.dur }
                    PropertyAction {}
                    NumberAnimation { target: dateT; property: "opacity"; to: 0.75; duration: compact.app.dur }
                }
            }
        }
    }

    // pulsing dot: meeting running / starting within 15 min, or a birthday today
    Rectangle {
        id: dot
        readonly property bool bday: compact.app.todayBirthdays.length > 0
        visible: compact.soon || bday
        width: Math.max(5, Math.round(compact.thickness * 0.13))
        height: width
        radius: width / 2
        color: compact.soon && compact.app.nextEvent ? compact.app.nextEvent.color : compact.app.birthdayColor
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Math.round(compact.thickness * 0.08)

        Rectangle {
            anchors.centerIn: parent
            width: parent.width
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 1.5
            border.color: dot.color
            SequentialAnimation on scale {
                running: dot.visible && compact.app.anim
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 2.6; duration: 1400; easing.type: Easing.OutCubic }
                PauseAnimation { duration: 600 }
            }
            SequentialAnimation on opacity {
                running: dot.visible && compact.app.anim
                loops: Animation.Infinite
                NumberAnimation { from: 0.9; to: 0; duration: 1400; easing.type: Easing.OutCubic }
                PauseAnimation { duration: 600 }
            }
        }
    }
}
