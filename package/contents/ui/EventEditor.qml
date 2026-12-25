import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

// Slide-in editor for offline events stored on this PC.
Rectangle {
    id: ed
    property var app
    property var editing: null          // stored event object, or null for a new one
    property string error: ""
    property int colorIdx: 0
    signal done()

    readonly property var swatches: ["#7aa2f7", "#9ece6a", "#bb9af7", "#e0af68", "#f7768e", "#7dcfff", "#ff9e64"]
    readonly property var repeats: ["none", "daily", "weekly", "monthly", "yearly"]

    function tint(c, a) { var q = Qt.lighter(c, 1.0); return Qt.rgba(q.r, q.g, q.b, a); }
    function pad(n) { return (n < 10 ? "0" : "") + n; }
    function ymd(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()); }
    function validTime(t) { return /^([01]?\d|2[0-3]):[0-5]\d$/.test(t); }
    function norm(t) { var p = t.split(":"); return pad(+p[0]) + ":" + p[1]; }

    function load() {
        error = "";
        if (editing) {
            titleF.text = editing.title || "";
            allDay.checked = !!editing.allDay;
            startF.text = editing.start || "09:00";
            endF.text = editing.end || "10:00";
            repeatBox.currentIndex = Math.max(0, repeats.indexOf(editing.repeat || "none"));
            locationF.text = editing.location || "";
            colorIdx = Math.max(0, swatches.indexOf(editing.color));
            var p = (editing.date || ymd(new Date())).split("-");
            var d = new Date(+p[0], +p[1] - 1, +p[2]);
            app.selectDay(d);
            app.displayedMonth = new Date(d.getFullYear(), d.getMonth(), 1);
        } else {
            titleF.text = "";
            allDay.checked = false;
            var h = Math.min(22, new Date().getHours() + 1);
            startF.text = pad(h) + ":00";
            endF.text = pad(h + 1) + ":00";
            repeatBox.currentIndex = 0;
            locationF.text = "";
            colorIdx = 0;
        }
        titleF.forceActiveFocus();
    }

    function save() {
        var title = titleF.text.trim();
        if (!title) { error = i18n("Give the event a title"); titleF.forceActiveFocus(); return; }
        if (!allDay.checked && (!validTime(startF.text) || !validTime(endF.text))) {
            error = i18n("Use times like 09:30 or 18:00"); return;
        }
        var obj = {
            id: editing ? editing.id : Date.now().toString(36) + Math.floor(Math.random() * 1000).toString(36),
            title: title,
            date: ymd(app.selectedDate),
            allDay: allDay.checked,
            start: allDay.checked ? "" : norm(startF.text),
            end: allDay.checked ? "" : norm(endF.text),
            repeat: repeats[repeatBox.currentIndex],
            location: locationF.text.trim(),
            color: swatches[colorIdx]
        };
        var list = app.localEvents.filter(function (x) { return x.id !== obj.id; });
        list.push(obj);
        app.saveLocal(list);
        done();
    }
    function remove() {
        if (!editing) return;
        app.saveLocal(app.localEvents.filter(function (x) { return x.id !== editing.id; }));
        done();
    }

    radius: 12
    color: Kirigami.Theme.backgroundColor
    border.width: 1
    border.color: tint(swatches[colorIdx], 0.5)
    Behavior on border.color { ColorAnimation { duration: ed.app.dur } }

    // keep clicks from reaching the agenda underneath
    MouseArea { anchors.fill: parent }

    Keys.onEscapePressed: done()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            Rectangle {
                width: 10; height: 10; radius: 5
                color: ed.swatches[ed.colorIdx]
                Behavior on color { ColorAnimation { duration: ed.app.dur } }
            }
            Kirigami.Heading {
                level: 4
                Layout.fillWidth: true
                text: ed.editing ? i18n("Edit event") : i18n("New event")
            }
            PlasmaComponents.Label {
                text: i18n("saved on this PC")
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                opacity: 0.5
            }
        }

        PlasmaComponents.TextField {
            id: titleF
            Layout.fillWidth: true
            placeholderText: i18n("Title")
            onAccepted: ed.save()
            Keys.onEscapePressed: ed.done()
        }

        // date: follows the day selected in the calendar
        RowLayout {
            Layout.fillWidth: true
            Kirigami.Icon {
                source: "view-calendar-day"
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                opacity: 0.7
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: Qt.locale().toString(ed.app.selectedDate, "dddd, d MMMM yyyy")
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            PlasmaComponents.ToolButton {
                icon.name: "go-previous"
                onClicked: ed.app.selectDay(ed.app.addDays(ed.app.selectedDate, -1))
            }
            PlasmaComponents.ToolButton {
                icon.name: "go-next"
                onClicked: ed.app.selectDay(ed.app.addDays(ed.app.selectedDate, 1))
            }
        }
        PlasmaComponents.Label {
            text: i18n("Tip: click a day in the calendar to change the date")
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            opacity: 0.5
        }

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.CheckBox {
                id: allDay
                text: i18n("All day")
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents.TextField {
                id: startF
                enabled: !allDay.checked
                opacity: enabled ? 1 : 0.4
                Layout.preferredWidth: Kirigami.Units.gridUnit * 3.5
                horizontalAlignment: Text.AlignHCenter
                inputMethodHints: Qt.ImhTime
                placeholderText: "09:00"
                onAccepted: ed.save()
                onEditingFinished: {
                    // keep the end one hour after a changed start
                    if (ed.validTime(text) && (!ed.validTime(endF.text) || ed.norm(endF.text) <= ed.norm(text))) {
                        var h = (parseInt(text.split(":")[0], 10) + 1) % 24;
                        endF.text = ed.pad(h) + ":" + text.split(":")[1];
                    }
                }
                Behavior on opacity { NumberAnimation { duration: ed.app.dur } }
            }
            PlasmaComponents.Label { text: "–"; opacity: allDay.checked ? 0.4 : 1 }
            PlasmaComponents.TextField {
                id: endF
                enabled: !allDay.checked
                opacity: enabled ? 1 : 0.4
                Layout.preferredWidth: Kirigami.Units.gridUnit * 3.5
                horizontalAlignment: Text.AlignHCenter
                inputMethodHints: Qt.ImhTime
                placeholderText: "10:00"
                onAccepted: ed.save()
                Behavior on opacity { NumberAnimation { duration: ed.app.dur } }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.Label { text: i18n("Repeat:") }
            PlasmaComponents.ComboBox {
                id: repeatBox
                Layout.fillWidth: true
                // Plasma's ComboBox derives implicitWidth from its own content item,
                // which loops; measure the shown text directly instead (same value).
                implicitWidth: Math.ceil(repeatMetrics.advanceWidth) + leftPadding + rightPadding
                TextMetrics { id: repeatMetrics; font: repeatBox.font; text: repeatBox.displayText }
                model: [i18n("Never"), i18n("Every day"), i18n("Every week"), i18n("Every month"), i18n("Every year")]
            }
        }

        PlasmaComponents.TextField {
            id: locationF
            Layout.fillWidth: true
            placeholderText: i18n("Location (optional)")
            onAccepted: ed.save()
        }

        // color swatches
        Row {
            spacing: 6
            Repeater {
                model: ed.swatches
                Rectangle {
                    required property var modelData
                    required property int index
                    width: 18; height: 18; radius: 9
                    color: modelData
                    border.width: index === ed.colorIdx ? 2 : 0
                    border.color: Kirigami.Theme.textColor
                    scale: index === ed.colorIdx ? 1.15 : swMouse.containsMouse ? 1.1 : 1
                    Behavior on scale { NumberAnimation { duration: ed.app.dur; easing.type: Easing.OutBack } }
                    MouseArea {
                        id: swMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ed.colorIdx = index
                    }
                }
            }
        }

        PlasmaComponents.Label {
            visible: ed.error.length > 0
            text: ed.error
            color: Kirigami.Theme.negativeTextColor
        }

        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.Button {
                visible: !!ed.editing
                icon.name: "edit-delete"
                text: i18n("Delete")
                onClicked: ed.remove()
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents.Button {
                text: i18n("Cancel")
                onClicked: ed.done()
            }
            PlasmaComponents.Button {
                icon.name: "dialog-ok-apply"
                text: i18n("Save")
                onClicked: ed.save()
            }
        }
    }
}
