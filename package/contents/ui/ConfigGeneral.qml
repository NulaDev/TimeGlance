import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import org.kde.kquickcontrols as KQuickControls

KCM.SimpleKCM {
    id: page

    property alias cfg_use24h: use24h.checked
    property alias cfg_showSeconds: showSeconds.checked
    property alias cfg_boldTime: boldTime.checked
    property alias cfg_panelWeekday: weekday.checked
    property alias cfg_panelWeekdayFull: weekdayFull.checked
    property alias cfg_panelDay: day.checked
    property alias cfg_panelYear: year.checked
    property alias cfg_panelCustomFormat: custom.text
    property alias cfg_showWeekNumbers: weekNumbers.checked
    property alias cfg_agendaDays: agendaDays.value
    property alias cfg_animations: animations.checked
    property int cfg_panelLayout
    property int cfg_panelMonthStyle
    property int cfg_firstDayOfWeek
    property string cfg_accentColor

    // same logic as the widget, for the live preview
    readonly property string previewDate: {
        var d = new Date();
        if (cfg_panelLayout === 2) return "";
        if (custom.text.trim().length) return Qt.locale().toString(d, custom.text);
        var ms = cfg_panelMonthStyle, fmt;
        if (ms === 1) {
            fmt = [day.checked ? "dd" : "", "MM", year.checked ? "yyyy" : ""].filter(x => x).join(".");
            if (!year.checked) fmt += ".";
        } else {
            fmt = [day.checked ? "d" : "", ms === 2 ? "MMM" : ms === 3 ? "MMMM" : "", year.checked ? "yyyy" : ""]
                  .filter(x => x).join(" ");
        }
        var out = fmt ? Qt.locale().toString(d, fmt) : "";
        if (weekday.checked) {
            var w = Qt.locale().toString(d, weekdayFull.checked ? "dddd" : "ddd");
            out = out ? w + ", " + out : w;
        }
        return out;
    }
    readonly property string previewTime: {
        var d = new Date();
        if (use24h.checked) return Qt.formatTime(d, showSeconds.checked ? "HH:mm:ss" : "HH:mm");
        return Qt.formatTime(d, showSeconds.checked ? "h:mm:ss AP" : "h:mm AP");
    }

    Kirigami.FormLayout {

        // ---------------------------------------------------- panel preview
        Rectangle {
            Kirigami.FormData.label: i18n("Preview:")
            implicitWidth: Math.max(previewCol.implicitWidth + Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 8)
            implicitHeight: Kirigami.Units.gridUnit * 2.6
            radius: 6
            color: Kirigami.Theme.alternateBackgroundColor
            border.width: 1
            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.15)
            GridLayout {
                id: previewCol
                anchors.centerIn: parent
                flow: page.cfg_panelLayout === 1 ? GridLayout.LeftToRight : GridLayout.TopToBottom
                rowSpacing: -2
                columnSpacing: Kirigami.Units.largeSpacing
                QQC2.Label {
                    Layout.alignment: Qt.AlignHCenter
                    text: page.previewTime
                    font.weight: boldTime.checked ? Font.DemiBold : Font.Normal
                    font.pixelSize: page.cfg_panelLayout === 0 && page.previewDate ? 15 : 18
                }
                QQC2.Label {
                    Layout.alignment: Qt.AlignHCenter
                    visible: page.previewDate.length > 0
                    text: page.previewDate
                    opacity: 0.75
                    font.pixelSize: page.cfg_panelLayout === 1 ? 15 : 10
                }
            }
        }

        // ---------------------------------------------------------- clock
        QQC2.CheckBox {
            id: use24h
            Kirigami.FormData.label: i18n("Time:")
            text: i18n("24-hour clock")
        }
        QQC2.CheckBox { id: showSeconds; text: i18n("Show seconds") }
        QQC2.CheckBox { id: boldTime; text: i18n("Bold") }

        QQC2.ComboBox {
            Kirigami.FormData.label: i18n("Panel layout:")
            model: [i18n("Time above date"), i18n("Time and date on one line"), i18n("Time only")]
            currentIndex: page.cfg_panelLayout
            onActivated: index => page.cfg_panelLayout = index
        }

        // ----------------------------------------------------------- date
        QQC2.CheckBox {
            id: weekday
            Kirigami.FormData.label: i18n("Date shows:")
            enabled: page.cfg_panelLayout !== 2 && !custom.text.length
            text: i18n("Weekday")
        }
        QQC2.CheckBox {
            id: weekdayFull
            enabled: weekday.checked && weekday.enabled
            text: i18n("Full weekday name (Monday instead of Mon)")
            leftPadding: Kirigami.Units.gridUnit
        }
        QQC2.CheckBox {
            id: day
            enabled: page.cfg_panelLayout !== 2 && !custom.text.length
            text: i18n("Day of month")
        }
        RowLayout {
            enabled: page.cfg_panelLayout !== 2 && !custom.text.length
            QQC2.Label { text: i18n("Month:") }
            QQC2.ComboBox {
                model: [i18n("Hidden"), i18n("Number (30.11.)"), i18n("Short name (Nov)"), i18n("Full name (November)")]
                currentIndex: page.cfg_panelMonthStyle
                onActivated: index => page.cfg_panelMonthStyle = index
            }
        }
        QQC2.CheckBox {
            id: year
            enabled: page.cfg_panelLayout !== 2 && !custom.text.length
            text: i18n("Year")
        }
        QQC2.TextField {
            id: custom
            Kirigami.FormData.label: i18n("Custom format:")
            enabled: page.cfg_panelLayout !== 2
            placeholderText: i18n("optional, e.g. dddd, d. MMMM yyyy")
            Layout.preferredWidth: Kirigami.Units.gridUnit * 14
        }
        QQC2.Label {
            text: i18n("d = day, ddd/dddd = weekday, M/MM/MMM/MMMM = month, yy/yyyy = year")
            font: Kirigami.Theme.smallFont
            opacity: 0.6
        }

        Item { Kirigami.FormData.isSection: true }

        // ------------------------------------------------------- calendar
        QQC2.ComboBox {
            Kirigami.FormData.label: i18n("Week starts on:")
            readonly property var values: [-1, 1, 0, 6]
            model: [i18n("Use region default"), i18n("Monday"), i18n("Sunday"), i18n("Saturday")]
            currentIndex: Math.max(0, values.indexOf(page.cfg_firstDayOfWeek))
            onActivated: index => page.cfg_firstDayOfWeek = values[index]
        }
        QQC2.CheckBox { id: weekNumbers; text: i18n("Show week numbers") }
        QQC2.SpinBox {
            id: agendaDays
            Kirigami.FormData.label: i18n("Agenda shows:")
            from: 1
            to: 60
            textFromValue: (v, locale) => i18np("%1 day", "%1 days", v)
            valueFromText: (t, locale) => parseInt(t, 10)
        }

        Item { Kirigami.FormData.isSection: true }

        // ---------------------------------------------------------- looks
        QQC2.CheckBox {
            id: animations
            Kirigami.FormData.label: i18n("Look:")
            text: i18n("Animations")
        }
        QQC2.CheckBox {
            id: systemAccent
            text: i18n("Use system accent color")
            checked: page.cfg_accentColor === ""
            onToggled: page.cfg_accentColor = checked ? "" : accentButton.color.toString()
        }
        KQuickControls.ColorButton {
            id: accentButton
            Kirigami.FormData.label: i18n("Accent color:")
            enabled: !systemAccent.checked
            color: page.cfg_accentColor !== "" ? page.cfg_accentColor : Kirigami.Theme.highlightColor
            onAccepted: c => page.cfg_accentColor = c.toString()
        }
    }
}
