import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("General")
        icon: "preferences-system-time"
        source: "ConfigGeneral.qml"
    }
    ConfigCategory {
        name: i18n("Calendars")
        icon: "view-calendar"
        source: "ConfigCalendars.qml"
    }
}
