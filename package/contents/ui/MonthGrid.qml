import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: grid
    property var app
    spacing: Kirigami.Units.smallSpacing

    readonly property date month: app.displayedMonth
    readonly property int monthIndex: month.getFullYear() * 12 + month.getMonth()
    readonly property bool weekNums: app.cfg.showWeekNumbers
    readonly property real weekNumW: weekNums ? Kirigami.Units.gridUnit * 1.8 : 0
    readonly property date gridStart: {
        var first = new Date(month.getFullYear(), month.getMonth(), 1);
        var off = (first.getDay() - app.firstDay + 7) % 7;
        return new Date(first.getFullYear(), first.getMonth(), 1 - off);
    }
    function tint(c, a) { var q = Qt.lighter(c, 1.0); return Qt.rgba(q.r, q.g, q.b, a); }

    property int lastMonthIndex: 0
    Component.onCompleted: lastMonthIndex = monthIndex
    onMonthIndexChanged: {
        var dir = monthIndex > lastMonthIndex ? 1 : -1;
        lastMonthIndex = monthIndex;
        if (!app.anim) return;
        slideFrom.to = 0;
        slideFrom.from = dir * Kirigami.Units.gridUnit * 3;
        monthSlide.restart();
        titleSlide.from = dir * 16;
        titleAnim.restart();
    }

    // ------------------------------------------------------------ header
    RowLayout {
        Layout.fillWidth: true
        spacing: 0

        Item {
            Layout.fillWidth: true
            implicitHeight: title.implicitHeight
            clip: true
            Kirigami.Heading {
                id: title
                level: 2
                width: parent.width
                elide: Text.ElideRight
                font.weight: Font.DemiBold
                transform: Translate { id: titleShift }
                text: {
                    var m = Qt.locale().standaloneMonthName(grid.month.getMonth(), Locale.LongFormat);
                    m = m.charAt(0).toUpperCase() + m.slice(1);
                    return m + " " + grid.month.getFullYear();
                }
                ParallelAnimation {
                    id: titleAnim
                    NumberAnimation { id: titleSlide; target: titleShift; property: "x"; to: 0; duration: grid.app.dur * 2; easing.type: Easing.OutCubic }
                    NumberAnimation { target: title; property: "opacity"; from: 0; to: 1; duration: grid.app.dur * 2 }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: grid.app.goToday()
            }
        }
        PlasmaComponents.ToolButton {
            icon.name: "go-previous"
            onClicked: grid.app.shiftMonth(-1)
            QQC2.ToolTip.text: i18n("Previous month")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        PlasmaComponents.ToolButton {
            text: i18n("Today")
            enabled: grid.monthIndex !== grid.app.now.getFullYear() * 12 + grid.app.now.getMonth()
                     || grid.app.selectedKey !== grid.app.todayKey
            onClicked: grid.app.goToday()
        }
        PlasmaComponents.ToolButton {
            icon.name: "go-next"
            onClicked: grid.app.shiftMonth(1)
            QQC2.ToolTip.text: i18n("Next month")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        PlasmaComponents.ToolButton {
            visible: !grid.app.loading
            icon.name: "view-refresh"
            onClicked: grid.app.refresh()
            QQC2.ToolTip.text: i18n("Refresh calendars")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
        PlasmaComponents.BusyIndicator {
            visible: grid.app.loading
            running: visible
            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
        }
        PlasmaComponents.ToolButton {
            icon.name: "configure"
            onClicked: Plasmoid.internalAction("configure").trigger()
            QQC2.ToolTip.text: i18n("Configure…")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }

    // ---------------------------------------------------- weekday names
    RowLayout {
        Layout.fillWidth: true
        spacing: 0
        Item { visible: grid.weekNums; Layout.preferredWidth: grid.weekNumW }
        Repeater {
            model: 7
            PlasmaComponents.Label {
                required property int index
                readonly property int dow: (grid.app.firstDay + index) % 7
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                horizontalAlignment: Text.AlignHCenter
                text: Qt.locale().dayName(dow, Locale.ShortFormat)
                font.weight: Font.DemiBold
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                color: dow === grid.app.now.getDay() ? grid.app.accent : Kirigami.Theme.textColor
                opacity: dow === grid.app.now.getDay() ? 1 : (dow === 0 || dow === 6) ? 0.5 : 0.75
            }
        }
    }

    // ------------------------------------------------------------ days
    Item {
        id: daysArea
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true

        readonly property real cellW: (width - grid.weekNumW) / 7
        readonly property real cellH: height / 6
        readonly property real bubbleSize: Math.min(cellW, cellH) * 0.9

        property real wheelAcc: 0
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                daysArea.wheelAcc += event.angleDelta.y;
                if (Math.abs(daysArea.wheelAcc) >= 120) {
                    grid.app.shiftMonth(daysArea.wheelAcc > 0 ? -1 : 1);
                    daysArea.wheelAcc = 0;
                }
            }
        }

        Item {
            id: sliding
            width: parent.width
            height: parent.height
            ParallelAnimation {
                id: monthSlide
                NumberAnimation { id: slideFrom; target: sliding; property: "x"; duration: grid.app.dur * 2; easing.type: Easing.OutCubic }
                NumberAnimation { target: sliding; property: "opacity"; from: 0.15; to: 1; duration: grid.app.dur * 2; easing.type: Easing.OutCubic }
            }

            // gliding selection marker
            Rectangle {
                id: selector
                readonly property int idx: Math.round((grid.app.selectedDate - grid.gridStart) / 86400000)
                visible: idx >= 0 && idx < 42 && grid.app.selectedKey !== grid.app.todayKey
                width: daysArea.bubbleSize
                height: width
                radius: width * 0.3
                color: grid.tint(grid.app.accent, 0.22)
                border.width: 1.5
                border.color: grid.tint(grid.app.accent, 0.8)
                x: grid.weekNumW + (idx % 7) * daysArea.cellW + (daysArea.cellW - width) / 2
                y: Math.floor(idx / 7) * daysArea.cellH + (daysArea.cellH - height) / 2
                Behavior on x { enabled: grid.app.anim; NumberAnimation { duration: grid.app.dur * 1.4; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
                Behavior on y { enabled: grid.app.anim; NumberAnimation { duration: grid.app.dur * 1.4; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                Repeater {
                    model: 6
                    RowLayout {
                        id: weekRow
                        required property int index
                        readonly property date weekStart: grid.app.addDays(grid.gridStart, index * 7)
                        readonly property bool currentWeek: grid.app.dayKey(weekStart) <= grid.app.todayKey
                                                            && grid.app.todayKey < grid.app.dayKey(grid.app.addDays(weekStart, 7))
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        PlasmaComponents.Label {
                            visible: grid.weekNums
                            Layout.preferredWidth: grid.weekNumW
                            Layout.fillHeight: true
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: grid.app.weekNumber(grid.app.addDays(weekRow.weekStart, (4 - grid.app.firstDay + 7) % 7))
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            font.weight: weekRow.currentWeek ? Font.Bold : Font.Normal
                            color: weekRow.currentWeek ? grid.app.accent : Kirigami.Theme.textColor
                            opacity: weekRow.currentWeek ? 0.9 : 0.35
                        }

                        Repeater {
                            model: 7
                            Item {
                                id: cell
                                required property int index
                                readonly property date d: grid.app.addDays(weekRow.weekStart, index)
                                readonly property int key: grid.app.dayKey(d)
                                readonly property bool inMonth: d.getMonth() === grid.month.getMonth()
                                readonly property bool isToday: key === grid.app.todayKey
                                readonly property bool weekend: d.getDay() === 0 || d.getDay() === 6
                                readonly property var dayEvents: grid.app.eventsOn(key)
                                readonly property bool hasBirthday: dayEvents.some(function (e) { return e.birthday; })
                                readonly property var dotColors: {
                                    var seen = {}, out = [];
                                    for (var i = 0; i < dayEvents.length && out.length < 3; i++) {
                                        var c = String(dayEvents[i].color);
                                        if (!seen[c]) { seen[c] = true; out.push(dayEvents[i].color); }
                                    }
                                    while (out.length && out.length < Math.min(3, dayEvents.length)) out.push(out[0]);
                                    return out;
                                }
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 1

                                // busy-day heat tint
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: daysArea.bubbleSize
                                    height: width
                                    radius: width * 0.3
                                    visible: !cell.isToday && cell.inMonth && cell.dayEvents.length > 0
                                    color: grid.tint(Kirigami.Theme.textColor, Math.min(0.10, 0.025 * cell.dayEvents.length))
                                }

                                // today: glowing pulse
                                Rectangle {
                                    id: glow
                                    visible: cell.isToday && grid.app.anim
                                    anchors.centerIn: bubble
                                    width: bubble.width
                                    height: width
                                    radius: bubble.radius
                                    color: "transparent"
                                    border.width: 2
                                    border.color: grid.app.accent
                                    SequentialAnimation on scale {
                                        running: glow.visible && grid.visible && grid.app.expanded
                                        loops: Animation.Infinite
                                        NumberAnimation { from: 1; to: 1.28; duration: 1600; easing.type: Easing.OutCubic }
                                        PauseAnimation { duration: 900 }
                                    }
                                    SequentialAnimation on opacity {
                                        running: glow.visible && grid.visible && grid.app.expanded
                                        loops: Animation.Infinite
                                        NumberAnimation { from: 0.8; to: 0; duration: 1600; easing.type: Easing.OutCubic }
                                        PauseAnimation { duration: 900 }
                                    }
                                }

                                Rectangle {
                                    id: bubble
                                    anchors.centerIn: parent
                                    width: daysArea.bubbleSize
                                    height: width
                                    radius: width * 0.3
                                    scale: mouse.pressed ? 0.92 : mouse.containsMouse ? 1.08 : 1
                                    Behavior on scale { NumberAnimation { duration: grid.app.dur; easing.type: Easing.OutBack } }
                                    color: cell.isToday ? grid.app.accent
                                         : mouse.containsMouse ? grid.tint(Kirigami.Theme.textColor, 0.10)
                                         : "transparent"
                                    gradient: cell.isToday ? todayGrad : null
                                    Gradient {
                                        id: todayGrad
                                        GradientStop { position: 0; color: Qt.lighter(grid.app.accent, 1.18) }
                                        GradientStop { position: 1; color: grid.app.accent }
                                    }
                                    Behavior on color { ColorAnimation { duration: grid.app.dur } }

                                    PlasmaComponents.Label {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: cell.dayEvents.length ? -parent.height * 0.08 : 0
                                        text: cell.d.getDate()
                                        font.pixelSize: Math.max(10, Math.min(parent.height * 0.38, Kirigami.Units.gridUnit * 1.25))
                                        font.weight: cell.isToday ? Font.Bold : cell.inMonth ? Font.DemiBold : Font.Normal
                                        font.features: { "tnum": 1 }
                                        color: cell.isToday ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                                        opacity: cell.isToday ? 1 : !cell.inMonth ? 0.28 : cell.weekend ? 0.6 : 1
                                    }

                                    Row {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: parent.height * 0.14
                                        spacing: 3
                                        opacity: cell.inMonth ? 1 : 0.4
                                        Repeater {
                                            model: cell.dotColors
                                            Rectangle {
                                                id: dotR
                                                required property var modelData
                                                required property int index
                                                width: Math.max(4, bubble.height * 0.09)
                                                height: width
                                                radius: width / 2
                                                color: cell.isToday ? Kirigami.Theme.highlightedTextColor : modelData
                                                scale: 0
                                                Component.onCompleted: popIn.start()
                                                SequentialAnimation {
                                                    id: popIn
                                                    PauseAnimation { duration: grid.app.anim ? (cell.index + weekRow.index * 7) * 6 + index * 40 : 0 }
                                                    NumberAnimation {
                                                        target: dotR; property: "scale"; to: 1
                                                        duration: grid.app.anim ? grid.app.dur * 1.4 : 0
                                                        easing.type: Easing.OutBack; easing.overshoot: 2.5
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // birthday cake badge
                                Kirigami.Icon {
                                    visible: cell.hasBirthday && cell.inMonth
                                    source: "view-calendar-birthday"
                                    width: Math.max(10, bubble.width * 0.32)
                                    height: width
                                    anchors.right: bubble.right
                                    anchors.top: bubble.top
                                    anchors.rightMargin: -width * 0.25
                                    anchors.topMargin: -height * 0.25
                                }

                                MouseArea {
                                    id: mouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        grid.app.selectDay(cell.d);
                                        if (!cell.inMonth) grid.app.displayedMonth = new Date(cell.d.getFullYear(), cell.d.getMonth(), 1);
                                    }
                                    onDoubleClicked: grid.app.openGoogle(cell.d)
                                }
                                QQC2.ToolTip.visible: mouse.containsMouse && dayEvents.length > 0
                                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                                QQC2.ToolTip.text: {
                                    var lines = [];
                                    for (var i = 0; i < dayEvents.length && i < 6; i++) {
                                        var e = dayEvents[i];
                                        lines.push(e.birthday ? "🎂 " + e.title + (e.age ? " (" + e.age + ")" : "")
                                                   : (e.allDay ? "• " : "• " + grid.app.formatShortTime(e.start) + "  ") + e.title);
                                    }
                                    if (dayEvents.length > 6) lines.push(i18n("…and %1 more", dayEvents.length - 6));
                                    // Titles come from the internet: never let the tooltip read them as HTML
                                    return lines.join("\n").replace(/</g, "‹");
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------- legend + status
    Flow {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        visible: legend.count > 1
        Repeater {
            id: legend
            model: {
                var a = grid.app.calendars.filter(c => c.enabled !== false)
                        .map(c => ({ name: c.name || i18n("Calendar"), color: c.color || grid.app.accent }));
                if (grid.app.cfg.showBirthdays && grid.app.events.some(e => e.birthday))
                    a.push({ name: i18n("Birthdays"), color: grid.app.birthdayColor });
                return a;
            }
            Row {
                required property var modelData
                spacing: 4
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8; height: 8; radius: 4
                    color: modelData.color
                }
                PlasmaComponents.Label {
                    text: modelData.name
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    opacity: 0.75
                }
            }
        }
    }

    PlasmaComponents.Label {
        id: status
        Layout.fillWidth: true
        elide: Text.ElideRight
        font.pointSize: Kirigami.Theme.smallFont.pointSize
        readonly property var problems: grid.app.feedErrors.concat(grid.app.birthdayError ? [grid.app.birthdayError] : [])
        color: problems.length ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
        opacity: problems.length ? 1 : 0.5
        readonly property int eventsThisMonth: {
            var n = 0;
            var m = grid.month.getMonth(), y = grid.month.getFullYear();
            grid.app.events.forEach(function (e) {
                if (e.start.getMonth() === m && e.start.getFullYear() === y) n++;
            });
            return n;
        }
        text: {
            if (!grid.app.calendars.length && !grid.app.events.length) return i18n("No calendars configured");
            if (grid.app.loading && grid.app.lastUpdate.getTime() === 0) return i18n("Loading calendars…");
            if (problems.length) return problems.join("  ·  ");
            return (grid.app.lastUpdate.getTime() ? i18n("Updated %1", grid.app.formatShortTime(grid.app.lastUpdate)) + "  ·  " : "")
                   + i18np("%1 event this month", "%1 events this month", eventsThisMonth);
        }
        QQC2.ToolTip.visible: statusMouse.containsMouse && problems.length > 0
        QQC2.ToolTip.text: problems.join("\n")
        MouseArea {
            id: statusMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: grid.app.refresh()
        }
    }
}
