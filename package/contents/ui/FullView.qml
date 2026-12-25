import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

Item {
    id: full
    property var app

    readonly property real gu: Kirigami.Units.gridUnit
    Layout.preferredWidth: gu * 48
    Layout.preferredHeight: gu * 28
    Layout.minimumWidth: gu * 38
    Layout.minimumHeight: gu * 23

    function sameDay(a, b) { return app.dayKey(a) === app.dayKey(b); }
    function tint(c, a) { var q = Qt.lighter(c, 1.0); return Qt.rgba(q.r, q.g, q.b, a); }

    function eventTimeText(e, d) {
        if (e.birthday) {
            return e.age ? i18n("Birthday · turns %1", e.age) : i18n("Birthday");
        }
        if (e.allDay) {
            var days = Math.round((app.startOfDay(e.end) - app.startOfDay(e.start)) / 86400000);
            if (days <= 1) return i18n("All day");
            var n = Math.round((app.startOfDay(d) - app.startOfDay(e.start)) / 86400000) + 1;
            return i18n("Day %1/%2", n, days);
        }
        var startsHere = sameDay(e.start, d);
        var endsHere = e.end.getTime() <= app.addDays(d, 1).getTime();
        if (startsHere && endsHere) {
            if (e.end.getTime() === e.start.getTime()) return app.formatShortTime(e.start);
            return app.formatShortTime(e.start) + " – " + app.formatShortTime(e.end);
        }
        if (startsHere) return i18n("from %1", app.formatShortTime(e.start));
        if (endsHere) return i18n("until %1", app.formatShortTime(e.end));
        return i18n("All day");
    }

    readonly property bool viewingToday: app.selectedKey === app.todayKey

    readonly property var agendaItems: {
        app.eventsByDay; app.todayKey;
        var out = [];
        var days = viewingToday ? Math.max(1, app.cfg.agendaDays) : 1;
        for (var i = 0; i < days; i++) {
            var d = app.addDays(app.selectedDate, i);
            var ev = app.eventsOn(app.dayKey(d));
            if (!ev.length && i > 0) continue;
            out.push({ kind: "header", day: d, count: ev.length });
            if (!ev.length) out.push({ kind: "empty", day: d });
            for (var j = 0; j < ev.length; j++) out.push({ kind: "event", ev: ev[j], day: d });
        }
        return out;
    }

    // ---- entrance / stagger control
    property bool animateList: false
    property real secFrac: 0
    function intro() {
        if (!app.anim) return;
        animateList = true;
        staggerOff.restart();
        heroIntro.restart();
        rightIntro.restart();
    }
    function openEditor(ev) {
        editor.editing = ev && ev.local ? app.findLocal(ev.localId) : null;
        editor.open = true;
        editor.load();
    }
    function openEvent(ev, day) {
        if (ev && ev.local) openEditor(ev);
        else app.openGoogle(day);
    }
    Timer { id: staggerOff; interval: 900; onTriggered: full.animateList = false }
    Connections {
        target: full.app
        function onExpandedChanged() { if (full.app.expanded) full.intro(); else editor.open = false; }
        function onSelectedKeyChanged() { if (full.app.anim) { full.animateList = true; staggerOff.restart(); } }
    }
    Component.onCompleted: intro()

    Timer {     // smooth seconds ring while the popup is open
        interval: full.app.anim ? 50 : 1000
        repeat: true
        running: full.visible && full.app.expanded
        triggeredOnStart: true
        onTriggered: {
            var d = new Date();
            full.secFrac = (d.getSeconds() * 1000 + (full.app.anim ? d.getMilliseconds() : 0)) / 60000;
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        // ============================================================ LEFT
        Item {
            id: leftPane
            Layout.preferredWidth: full.gu * 21
            Layout.maximumWidth: full.gu * 23
            Layout.fillHeight: true
            clip: true

        ColumnLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.smallSpacing
            enabled: !editor.open
            opacity: editor.open ? 0.15 : 1
            Behavior on opacity { NumberAnimation { duration: full.app.dur } }

            // ---- hero clock card
            Item {
                id: hero
                Layout.fillWidth: true
                implicitHeight: heroRow.implicitHeight + Kirigami.Units.largeSpacing * 2
                transform: Translate { id: heroShift }

                ParallelAnimation {
                    id: heroIntro
                    NumberAnimation { target: hero; property: "opacity"; from: 0; to: 1; duration: full.app.dur * 2; easing.type: Easing.OutCubic }
                    NumberAnimation { target: heroShift; property: "y"; from: -14; to: 0; duration: full.app.dur * 2.4; easing.type: Easing.OutBack }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: full.tint(full.app.accent, 0.30) }
                        GradientStop { position: 1; color: full.tint(full.app.accent, 0.04) }
                    }
                    border.width: 1
                    border.color: full.tint(full.app.accent, 0.30)
                }

                RowLayout {
                    id: heroRow
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.largeSpacing

                    // seconds ring with weekday + day of month
                    Item {
                        id: ring
                        readonly property real s: full.gu * 4.6
                        implicitWidth: s
                        implicitHeight: s
                        Layout.alignment: Qt.AlignVCenter

                        Shape {
                            anchors.fill: parent
                            layer.enabled: true
                            layer.samples: 4
                            ShapePath {
                                strokeColor: full.tint(Kirigami.Theme.textColor, 0.12)
                                strokeWidth: 4
                                fillColor: "transparent"
                                PathAngleArc {
                                    centerX: ring.s / 2; centerY: ring.s / 2
                                    radiusX: ring.s / 2 - 3; radiusY: ring.s / 2 - 3
                                    startAngle: 0; sweepAngle: 360
                                }
                            }
                            ShapePath {
                                strokeColor: full.app.accent
                                strokeWidth: 4
                                fillColor: "transparent"
                                capStyle: ShapePath.RoundCap
                                PathAngleArc {
                                    centerX: ring.s / 2; centerY: ring.s / 2
                                    radiusX: ring.s / 2 - 3; radiusY: ring.s / 2 - 3
                                    startAngle: -90
                                    sweepAngle: Math.max(0.5, 360 * full.secFrac)
                                }
                            }
                        }
                        // tip of the seconds hand
                        Rectangle {
                            readonly property real a: (full.secFrac * 360 - 90) * Math.PI / 180
                            width: 9; height: 9; radius: 4.5
                            color: full.app.accent
                            border.width: 2
                            border.color: Kirigami.Theme.backgroundColor
                            x: ring.s / 2 + (ring.s / 2 - 3) * Math.cos(a) - width / 2
                            y: ring.s / 2 + (ring.s / 2 - 3) * Math.sin(a) - height / 2
                        }
                        Column {
                            anchors.centerIn: parent
                            spacing: -4
                            PlasmaComponents.Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Qt.locale().toString(full.app.now, "ddd").toUpperCase()
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                font.weight: Font.DemiBold
                                font.letterSpacing: 1
                                color: full.app.accent
                            }
                            PlasmaComponents.Label {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: full.app.now.getDate()
                                font.pixelSize: full.gu * 1.7
                                font.weight: Font.Bold
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        RollingText {
                            text: full.app.formatTime(full.app.now, false)
                            color: Kirigami.Theme.textColor
                            duration: full.app.anim ? Kirigami.Units.longDuration * 1.6 : 0
                            font.pixelSize: full.gu * 3.2
                            font.weight: Font.Light
                            font.features: { "tnum": 1 }
                        }
                        PlasmaComponents.Label {
                            Layout.fillWidth: true
                            text: Qt.locale().toString(full.app.now, "d MMMM yyyy")
                            elide: Text.ElideRight
                            opacity: 0.85
                        }
                        PlasmaComponents.Label {
                            visible: full.app.cfg.showWeekNumbers
                            text: i18n("Week %1 · day %2 of the year", full.app.weekNumber(full.app.now),
                                       Math.round((full.app.startOfDay(full.app.now) - new Date(full.app.now.getFullYear(), 0, 1)) / 86400000) + 1)
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            opacity: 0.55
                        }
                        // today's birthdays
                        Flow {
                            Layout.fillWidth: true
                            Layout.topMargin: full.app.todayBirthdays.length ? 4 : 0
                            spacing: 4
                            visible: full.app.todayBirthdays.length > 0
                            Repeater {
                                model: full.app.todayBirthdays
                                Rectangle {
                                    required property var modelData
                                    height: chip.implicitHeight + 4
                                    width: chip.implicitWidth + 12
                                    radius: height / 2
                                    color: full.tint(full.app.birthdayColor, 0.22)
                                    Row {
                                        id: chip
                                        anchors.centerIn: parent
                                        spacing: 3
                                        Kirigami.Icon {
                                            source: "view-calendar-birthday"
                                            width: Kirigami.Units.iconSizes.small; height: width
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        PlasmaComponents.Label {
                                            textFormat: Text.PlainText
                                            text: modelData.title + (modelData.age ? " · " + modelData.age : "")
                                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- next-up card
            Rectangle {
                id: nextCard
                readonly property var e: full.app.nextEvent
                readonly property bool running: !!e && e.start.getTime() <= full.app.now.getTime()
                readonly property color c: e ? e.color : full.app.accent
                visible: !!e && full.viewingToday
                Layout.fillWidth: true
                implicitHeight: nextCol.implicitHeight + Kirigami.Units.largeSpacing * 2
                radius: 10
                color: nextMouse.containsMouse ? full.tint(c, 0.24) : full.tint(c, 0.14)
                border.width: 1
                border.color: full.tint(c, 0.35)
                Behavior on color { ColorAnimation { duration: full.app.dur } }

                MouseArea {
                    id: nextMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: full.openEvent(nextCard.e, nextCard.e.start)
                }
                ColumnLayout {
                    id: nextCol
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing
                    spacing: 2
                    RowLayout {
                        spacing: 6
                        Rectangle {                // live dot
                            visible: nextCard.running
                            width: 7; height: 7; radius: 3.5
                            color: nextCard.c
                            SequentialAnimation on opacity {
                                running: nextCard.running && nextCard.visible && full.app.anim
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.25; duration: 700; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 1; duration: 700; easing.type: Easing.InOutSine }
                            }
                        }
                        PlasmaComponents.Label {
                            text: !nextCard.e ? "" : nextCard.running
                                  ? i18n("NOW · ends in %1", full.app.relative(nextCard.e.end - full.app.now))
                                  : (full.sameDay(nextCard.e.start, full.app.now)
                                     ? i18n("NEXT · in %1", full.app.relative(nextCard.e.start - full.app.now))
                                     : i18n("NEXT · %1 %2", full.app.dayLabel(nextCard.e.start), full.app.formatShortTime(nextCard.e.start)))
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.6
                            color: nextCard.c
                        }
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: nextCard.e ? nextCard.e.title : ""
                        font.weight: Font.DemiBold
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.1
                        elide: Text.ElideRight
                    }
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: !nextCard.e ? "" : full.eventTimeText(nextCard.e, nextCard.e.start) +
                              (nextCard.e.location ? "  ·  " + nextCard.e.location : "")
                        opacity: 0.75
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        visible: nextCard.running
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        height: 4
                        radius: 2
                        color: full.tint(Kirigami.Theme.textColor, 0.15)
                        Rectangle {
                            height: parent.height
                            radius: parent.radius
                            color: nextCard.c
                            width: !nextCard.e ? 0 : parent.width * Math.min(1, Math.max(0,
                                   (full.app.now - nextCard.e.start) / Math.max(1, nextCard.e.end - nextCard.e.start)))
                            Behavior on width { NumberAnimation { duration: full.app.dur * 3; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }

            // ---- agenda header
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                Kirigami.Heading {
                    level: 4
                    text: full.viewingToday ? i18n("Agenda") : full.app.dayLabel(full.app.selectedDate)
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }
                PlasmaComponents.ToolButton {
                    visible: !full.viewingToday
                    icon.name: "go-jump-today"
                    text: i18n("Today")
                    display: QQC2.AbstractButton.TextBesideIcon
                    onClicked: full.app.goToday()
                }
                PlasmaComponents.ToolButton {
                    icon.name: "internet-web-browser"
                    onClicked: full.app.newGoogleEvent()
                    QQC2.ToolTip.text: i18n("New event in Google Calendar (browser)")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
                PlasmaComponents.ToolButton {
                    icon.name: "list-add"
                    onClicked: full.openEditor(null)
                    QQC2.ToolTip.text: i18n("New event on this PC (works offline)")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
            }

            // ---- feed error banner
            Rectangle {
                visible: full.app.feedErrors.length > 0
                Layout.fillWidth: true
                implicitHeight: errLbl.implicitHeight + Kirigami.Units.smallSpacing * 2
                radius: 6
                color: full.tint(Kirigami.Theme.negativeTextColor, 0.14)
                border.width: 1
                border.color: full.tint(Kirigami.Theme.negativeTextColor, 0.35)
                PlasmaComponents.Label {
                    id: errLbl
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing
                    text: full.app.feedErrors.join(" · ")
                    color: Kirigami.Theme.negativeTextColor
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    wrapMode: Text.WordWrap
                }
            }

            // ---- agenda list
            ListView {
                id: agenda
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: full.agendaItems
                boundsBehavior: Flickable.StopAtBounds
                visible: full.app.calendars.length > 0 || full.app.events.length > 0
                QQC2.ScrollBar.vertical: PlasmaComponents.ScrollBar { }

                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property var e: modelData.kind === "event" ? modelData.ev : null
                    readonly property bool running: !!e && !e.allDay
                        && e.start.getTime() <= full.app.now.getTime() && e.end.getTime() > full.app.now.getTime()
                    readonly property bool past: !!e && !e.allDay && e.end.getTime() <= full.app.now.getTime()
                    width: ListView.view.width - Kirigami.Units.smallSpacing * 2
                    height: modelData.kind === "header" ? headerRow.implicitHeight + Kirigami.Units.smallSpacing * 2
                          : modelData.kind === "empty" ? emptyLabel.implicitHeight + Kirigami.Units.smallSpacing
                          : eventRow.implicitHeight + Kirigami.Units.smallSpacing * 2

                    // staggered entrance
                    transform: Translate { id: rowShift }
                    Component.onCompleted: {
                        if (full.animateList && full.app.anim) {
                            opacity = 0;
                            rowShift.x = 28;
                            enter.start();
                        }
                    }
                    SequentialAnimation {
                        id: enter
                        PauseAnimation { duration: Math.min(row.index, 14) * 28 }
                        ParallelAnimation {
                            NumberAnimation { target: row; property: "opacity"; to: 1; duration: full.app.dur * 1.6; easing.type: Easing.OutCubic }
                            NumberAnimation { target: rowShift; property: "x"; to: 0; duration: full.app.dur * 2; easing.type: Easing.OutBack }
                        }
                    }

                    // day header
                    RowLayout {
                        id: headerRow
                        visible: row.modelData.kind === "header"
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        readonly property bool isToday: row.modelData.kind === "header"
                                                        && full.app.dayKey(row.modelData.day) === full.app.todayKey
                        PlasmaComponents.Label {
                            text: row.modelData.kind === "header" ? full.app.dayLabel(row.modelData.day) : ""
                            font.weight: Font.DemiBold
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            color: headerRow.isToday ? full.app.accent : Kirigami.Theme.textColor
                        }
                        PlasmaComponents.Label {
                            visible: row.modelData.kind === "header" && row.modelData.count > 0
                            text: row.modelData.count || ""
                            font.pointSize: Kirigami.Theme.smallFont.pointSize * 0.9
                            opacity: 0.45
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: full.tint(headerRow.isToday ? full.app.accent : Kirigami.Theme.textColor, 0.35) }
                                GradientStop { position: 1; color: "transparent" }
                            }
                        }
                    }

                    PlasmaComponents.Label {
                        id: emptyLabel
                        visible: row.modelData.kind === "empty"
                        anchors.left: parent.left
                        anchors.leftMargin: Kirigami.Units.largeSpacing
                        anchors.verticalCenter: parent.verticalCenter
                        text: i18n("Nothing planned")
                        font.italic: true
                        opacity: 0.45
                    }

                    // event
                    Rectangle {
                        visible: !!row.e
                        anchors.fill: parent
                        radius: 8
                        color: evMouse.containsMouse ? full.tint(row.e ? row.e.color : Kirigami.Theme.textColor, 0.14)
                             : row.running ? full.tint(row.e.color, 0.12)
                             : (row.e && row.e.birthday) ? full.tint(row.e.color, 0.08)
                             : "transparent"
                        opacity: row.past ? 0.45 : 1
                        Behavior on color { ColorAnimation { duration: full.app.dur } }

                        MouseArea {
                            id: evMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: full.openEvent(row.e, row.modelData.day)
                        }

                        RowLayout {
                            id: eventRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Kirigami.Units.smallSpacing
                            anchors.rightMargin: Kirigami.Units.smallSpacing
                            spacing: Kirigami.Units.largeSpacing

                            Rectangle {
                                Layout.fillHeight: true
                                implicitWidth: evMouse.containsMouse || row.running ? 6 : 4
                                radius: 3
                                color: row.e ? row.e.color : "transparent"
                                Behavior on implicitWidth { NumberAnimation { duration: full.app.dur; easing.type: Easing.OutCubic } }
                            }
                            Kirigami.Icon {
                                visible: !!row.e && row.e.birthday
                                source: "view-calendar-birthday"
                                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                                scale: evMouse.containsMouse ? 1.2 : 1
                                rotation: evMouse.containsMouse ? -10 : 0
                                Behavior on scale { NumberAnimation { duration: full.app.dur; easing.type: Easing.OutBack } }
                                Behavior on rotation { NumberAnimation { duration: full.app.dur; easing.type: Easing.OutBack } }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                PlasmaComponents.Label {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: row.e ? row.e.title : ""
                                    font.weight: row.running || (row.e && row.e.birthday) ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                                PlasmaComponents.Label {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: !row.e ? "" : full.eventTimeText(row.e, row.modelData.day)
                                          + (row.e.location ? "  ·  " + row.e.location : "")
                                          + ((full.app.calendars.length > 1 || row.e.local) && !row.e.birthday ? "  ·  " + row.e.calendar : "")
                                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                                    opacity: 0.7
                                    elide: Text.ElideRight
                                }
                            }
                            PlasmaComponents.Label {      // countdown for upcoming events today
                                visible: !!row.e && !row.e.allDay && !row.past && !row.running
                                         && row.e.start.getTime() - full.app.now.getTime() < 12 * 3600000
                                text: row.e ? full.app.relative(row.e.start - full.app.now) : ""
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                opacity: 0.5
                            }
                        }
                    }
                }
            }

            // ---- first-run prompt
            ColumnLayout {
                visible: full.app.calendars.length === 0 && full.app.events.length === 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Kirigami.Units.largeSpacing
                Item { Layout.fillHeight: true }
                Kirigami.Icon {
                    source: "view-calendar"
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: Kirigami.Units.iconSizes.large
                    implicitHeight: implicitWidth
                    opacity: 0.6
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: i18n("Connect your Google Calendar to see your events here.")
                    opacity: 0.75
                }
                PlasmaComponents.Button {
                    Layout.alignment: Qt.AlignHCenter
                    icon.name: "list-add"
                    text: i18n("Add Calendar…")
                    onClicked: Plasmoid.internalAction("configure").trigger()
                }
                Item { Layout.fillHeight: true }
            }
        }

            EventEditor {
                id: editor
                property bool open: false
                app: full.app
                width: parent.width
                height: parent.height
                x: open ? 0 : -width - 20
                visible: open || x > -width - 10
                Behavior on x { NumberAnimation { duration: full.app.dur * 1.6; easing.type: Easing.OutCubic } }
                onDone: open = false
            }
        }

        Rectangle {
            Layout.fillHeight: true
            width: 1
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 0.5; color: full.tint(Kirigami.Theme.textColor, 0.18) }
                GradientStop { position: 1; color: "transparent" }
            }
        }

        // =========================================================== RIGHT
        MonthGrid {
            id: month
            app: full.app
            Layout.fillWidth: true
            Layout.fillHeight: true
            transform: Translate { id: rightShift }
            ParallelAnimation {
                id: rightIntro
                NumberAnimation { target: month; property: "opacity"; from: 0; to: 1; duration: full.app.dur * 2; easing.type: Easing.OutCubic }
                NumberAnimation { target: rightShift; property: "x"; from: 20; to: 0; duration: full.app.dur * 2.4; easing.type: Easing.OutCubic }
            }
        }
    }
}
