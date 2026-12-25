import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.kquickcontrols as KQuickControls
import QtQuick.Dialogs as Dialogs

KCM.SimpleKCM {
    id: page

    property string cfg_calendarsJson
    property alias cfg_refreshMinutes: refresh.value
    property alias cfg_showBirthdays: showBirthdays.checked
    property alias cfg_birthdaysFile: vcfPath.text
    property alias cfg_birthdaysManual: manual.text
    property string cfg_birthdayColor

    readonly property var swatches: ["#7aa2f7", "#9ece6a", "#bb9af7", "#e0af68", "#f7768e", "#7dcfff", "#ff9e64"]
    readonly property string holidaysUrl:
        "https://calendar.google.com/calendar/ical/sr.rs%23holiday%40group.v.calendar.google.com/public/basic.ics"

    ListModel { id: cals }

    function load() {
        cals.clear();
        var a = [];
        try { a = JSON.parse(cfg_calendarsJson || "[]"); } catch (e) { a = []; }
        a.forEach(function (c) {
            cals.append({ name: c.name || "", url: c.url || "", calColor: c.color || swatches[0],
                          shown: c.enabled !== false });
        });
    }
    function save() {
        var a = [];
        for (var i = 0; i < cals.count; i++) {
            var c = cals.get(i);
            a.push({ name: c.name, url: c.url.trim(), color: c.calColor, enabled: c.shown });
        }
        cfg_calendarsJson = JSON.stringify(a);
    }
    function add(name, url) {
        cals.append({ name: name, url: url, calColor: swatches[cals.count % swatches.length], shown: true });
        save();
    }
    Component.onCompleted: load()

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: true
            type: Kirigami.MessageType.Information
            text: i18n("<b>How to connect a Google Calendar</b><br>" +
                       "1. Open <a href=\"https://calendar.google.com/calendar/r/settings\">Google Calendar settings</a> in your browser.<br>" +
                       "2. On the left, under <i>Settings for my calendars</i>, click the calendar.<br>" +
                       "3. Scroll to <i>Integrate calendar</i> and copy <b>Secret address in iCal format</b>.<br>" +
                       "4. Click <i>Add calendar</i> below and paste it. Repeat for each calendar you want.<br><br>" +
                       "The secret address works like a password: anyone who has it can read the calendar. " +
                       "If it ever leaks, use <i>Reset</i> next to it in Google and paste the new one here.")
            onLinkActivated: link => Qt.openUrlExternally(link)
        }

        Repeater {
            model: cals
            delegate: Kirigami.AbstractCard {
                id: card
                required property int index
                required property string name
                required property string url
                required property string calColor
                required property bool shown
                Layout.fillWidth: true

                contentItem: GridLayout {
                    columns: 4
                    rowSpacing: Kirigami.Units.smallSpacing
                    columnSpacing: Kirigami.Units.smallSpacing

                    QQC2.CheckBox {
                        checked: card.shown
                        onToggled: { cals.setProperty(card.index, "shown", checked); page.save(); }
                        QQC2.ToolTip.text: i18n("Show this calendar")
                        QQC2.ToolTip.visible: hovered
                    }
                    QQC2.TextField {
                        Layout.fillWidth: true
                        text: card.name
                        placeholderText: i18n("Name (e.g. Personal, Work)")
                        onTextEdited: { cals.setProperty(card.index, "name", text); page.save(); }
                    }
                    KQuickControls.ColorButton {
                        color: card.calColor
                        onAccepted: c => { cals.setProperty(card.index, "calColor", c.toString()); page.save(); }
                    }
                    QQC2.ToolButton {
                        icon.name: "edit-delete-remove"
                        onClicked: { cals.remove(card.index); page.save(); }
                        QQC2.ToolTip.text: i18n("Remove calendar")
                        QQC2.ToolTip.visible: hovered
                    }

                    Item { implicitWidth: 1 }
                    Kirigami.PasswordField {
                        Layout.fillWidth: true
                        Layout.columnSpan: 3
                        text: card.url
                        placeholderText: "https://calendar.google.com/calendar/ical/…/private-…/basic.ics"
                        onTextEdited: { cals.setProperty(card.index, "url", text); page.save(); }
                    }
                }
            }
        }

        RowLayout {
            QQC2.Button {
                icon.name: "list-add"
                text: i18n("Add calendar")
                onClicked: page.add("", "")
            }
            QQC2.Button {
                icon.name: "flag"
                text: i18n("Add public holidays (Serbia)")
                onClicked: page.add(i18n("Holidays"), page.holidaysUrl)
            }
        }

        // ------------------------------------------------------- birthdays
        Kirigami.Separator { Layout.fillWidth: true; Layout.topMargin: Kirigami.Units.largeSpacing }
        Kirigami.Heading { level: 3; text: i18n("Birthdays") }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: true
            type: Kirigami.MessageType.Information
            text: i18n("Google does not include contact birthdays in the secret iCal address, so load them from your contacts instead:<br>" +
                       "1. Open <a href=\"https://contacts.google.com\">Google Contacts</a> → <i>Export</i> → <b>vCard (for iOS Contacts)</b>.<br>" +
                       "2. Pick the downloaded <i>contacts.vcf</i> below (move it somewhere permanent, e.g. ~/Documents).<br>" +
                       "Re-export whenever you add new birthdays. Duplicates with calendar events are hidden automatically.")
            onLinkActivated: link => Qt.openUrlExternally(link)
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC2.CheckBox {
                id: showBirthdays
                Kirigami.FormData.label: i18n("Show:")
                text: i18n("Birthdays (with age when the year is known)")
            }
            RowLayout {
                Kirigami.FormData.label: i18n("Contacts file:")
                enabled: showBirthdays.checked
                QQC2.TextField {
                    id: vcfPath
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                    placeholderText: "~/Documents/contacts.vcf"
                }
                QQC2.Button {
                    icon.name: "document-open"
                    text: i18n("Browse…")
                    onClicked: vcfDialog.open()
                }
            }
            KQuickControls.ColorButton {
                Kirigami.FormData.label: i18n("Birthday color:")
                enabled: showBirthdays.checked
                color: page.cfg_birthdayColor || "#f7768e"
                onAccepted: c => page.cfg_birthdayColor = c.toString()
            }
            QQC2.TextArea {
                id: manual
                Kirigami.FormData.label: i18n("Extra birthdays:")
                enabled: showBirthdays.checked
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                Layout.preferredHeight: Kirigami.Units.gridUnit * 5
                placeholderText: i18n("One per line:\nMama; 01.12.1965\nDeda; 24.12.")
            }
        }

        Dialogs.FileDialog {
            id: vcfDialog
            title: i18n("Choose exported contacts file")
            nameFilters: [i18n("vCard files (*.vcf *.vcard)"), i18n("All files (*)")]
            onAccepted: vcfPath.text = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""))
        }

        Kirigami.Separator { Layout.fillWidth: true; Layout.topMargin: Kirigami.Units.largeSpacing }

        Kirigami.FormLayout {
            Layout.fillWidth: true
            QQC2.SpinBox {
                id: refresh
                Kirigami.FormData.label: i18n("Refresh every:")
                from: 1
                to: 240
                textFromValue: (v, locale) => i18np("%1 minute", "%1 minutes", v)
                valueFromText: (t, locale) => parseInt(t, 10)
            }
        }
    }
}
