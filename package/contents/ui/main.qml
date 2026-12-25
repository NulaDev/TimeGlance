import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import "../code/ics.js" as ICS
import "../code/birthdays.js" as BDAY

PlasmoidItem {
    id: root

    // ---------------------------------------------------------------- state --
    property date now: new Date()
    property int todayKey: dayKey(now)
    property int minuteTick: Math.floor(now.getTime() / 60000)

    property date displayedMonth: new Date(new Date().getFullYear(), new Date().getMonth(), 1)
    property int selectedKey: dayKey(new Date())
    property date selectedDate: new Date()

    property var events: []          // [{title, location, start, end, allDay, color, calendar}]
    property var eventsByDay: ({})   // dayKey -> [events]
    property var rawFeeds: []        // [{cal, text}]
    property var feedErrors: []
    property bool loading: false
    property date lastUpdate: new Date(0)
    property int generation: 0
    property real windowStartMs: 0
    property real windowEndMs: 0
    property var vcardPeople: []
    property string birthdayError: ""
    property string bdayCmd: ""
    readonly property var localEvents: {
        try { var a = JSON.parse(cfg.localEventsJson || "[]"); return Array.isArray(a) ? a : []; }
        catch (e) { return []; }
    }
    readonly property var manualPeople: BDAY.parseManual(cfg.birthdaysManual || "")
    readonly property bool anim: cfg.animations && Kirigami.Units.longDuration > 0
    readonly property int dur: anim ? Kirigami.Units.longDuration : 0
    readonly property color birthdayColor: cfg.birthdayColor || "#f7768e"

    readonly property var cfg: Plasmoid.configuration
    readonly property color accent: cfg.accentColor && cfg.accentColor.length
                                    ? cfg.accentColor : Kirigami.Theme.highlightColor
    readonly property int firstDay: cfg.firstDayOfWeek >= 0 ? cfg.firstDayOfWeek
                                    : (Qt.locale().firstDayOfWeek % 7)
    readonly property var calendars: {
        try {
            var a = JSON.parse(cfg.calendarsJson || "[]");
            return Array.isArray(a) ? a : [];
        } catch (e) { return []; }
    }
    readonly property var nextEvent: {
        minuteTick; events;
        var t = Date.now();
        var limit = t + cfg.agendaDays * 86400000;
        for (var i = 0; i < events.length; i++) {
            var e = events[i];
            if (e.allDay) continue;
            if (e.end.getTime() > t && e.start.getTime() < limit) return e;
        }
        return null;
    }

    // ------------------------------------------------------------- helpers --
    function dayKey(d) { return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate(); }
    function startOfDay(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()); }
    function addDays(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); }

    function formatTime(d, withSeconds) {
        if (cfg.use24h) return Qt.formatTime(d, withSeconds ? "HH:mm:ss" : "HH:mm");
        return Qt.formatTime(d, withSeconds ? "h:mm:ss AP" : "h:mm AP");
    }
    function formatShortTime(d) {
        return cfg.use24h ? Qt.formatTime(d, "HH:mm") : Qt.formatTime(d, "h:mm AP");
    }
    function relative(ms) {
        var m = Math.max(0, Math.round(ms / 60000));
        if (m < 1) return i18n("now");
        if (m < 60) return i18n("%1 min", m);
        var h = Math.floor(m / 60), r = m % 60;
        if (h < 24) return r ? i18n("%1 h %2 min", h, r) : i18n("%1 h", h);
        var d = Math.round(h / 24);
        return i18np("%1 day", "%1 days", d);
    }
    function dayLabel(d) {
        var k = dayKey(d);
        if (k === todayKey) return i18n("Today");
        if (k === dayKey(addDays(now, 1))) return i18n("Tomorrow");
        if (k === dayKey(addDays(now, -1))) return i18n("Yesterday");
        return Qt.locale().toString(d, "dddd, d MMMM");
    }
    function panelDateText(d) {
        var c = cfg;
        if (c.panelCustomFormat && c.panelCustomFormat.trim().length)
            return Qt.locale().toString(d, c.panelCustomFormat);
        var ms = c.panelMonthStyle, fmt;
        if (ms === 1) {
            fmt = [c.panelDay ? "dd" : "", "MM", c.panelYear ? "yyyy" : ""].filter(function (x) { return x; }).join(".");
            if (!c.panelYear) fmt += ".";
        } else {
            fmt = [c.panelDay ? "d" : "", ms === 2 ? "MMM" : ms === 3 ? "MMMM" : "", c.panelYear ? "yyyy" : ""]
                  .filter(function (x) { return x; }).join(" ");
        }
        var out = fmt ? Qt.locale().toString(d, fmt) : "";
        if (c.panelWeekday) {
            var w = Qt.locale().toString(d, c.panelWeekdayFull ? "dddd" : "ddd");
            out = out ? w + ", " + out : w;
        }
        return out;
    }
    function eventsOn(key) { return eventsByDay[key] || []; }

    // ISO-8601 week number
    function weekNumber(d) {
        var t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        var dn = t.getUTCDay() || 7;
        t.setUTCDate(t.getUTCDate() + 4 - dn);
        var y0 = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
        return Math.ceil(((t - y0) / 86400000 + 1) / 7);
    }

    function openGoogle(d) {
        var day = d || selectedDate;
        Qt.openUrlExternally("https://calendar.google.com/calendar/r/day/" +
                             day.getFullYear() + "/" + (day.getMonth() + 1) + "/" + day.getDate());
    }
    function newGoogleEvent() {
        Qt.openUrlExternally("https://calendar.google.com/calendar/r/eventedit");
    }

    function selectDay(d) {
        selectedDate = startOfDay(d);
        selectedKey = dayKey(d);
    }
    function goToday() {
        displayedMonth = new Date(now.getFullYear(), now.getMonth(), 1);
        selectDay(now);
    }
    function shiftMonth(n) {
        displayedMonth = new Date(displayedMonth.getFullYear(), displayedMonth.getMonth() + n, 1);
    }

    // ------------------------------------------------------------ loading --
    function neededWindow() {
        var gridStart = new Date(displayedMonth.getFullYear(), displayedMonth.getMonth(), 1 - 7);
        var gridEnd = new Date(displayedMonth.getFullYear(), displayedMonth.getMonth() + 1, 14);
        var t0 = addDays(startOfDay(now), -1);
        var t1 = addDays(startOfDay(now), cfg.agendaDays + 2);
        return {
            start: gridStart < t0 ? gridStart : t0,
            end: gridEnd > t1 ? gridEnd : t1
        };
    }

    function rebuild() {
        var w = neededWindow();
        windowStartMs = w.start.getTime();
        windowEndMs = w.end.getTime();
        var all = [];
        for (var i = 0; i < rawFeeds.length; i++) {
            var f = rawFeeds[i];
            try {
                var res = ICS.parse(f.text, w.start, w.end);
                for (var j = 0; j < res.events.length; j++) {
                    var e = res.events[j];
                    e.color = f.cal.color || accent;
                    e.calendar = f.cal.name || res.name || i18n("Calendar");
                    all.push(e);
                }
            } catch (err) {
                console.warn("TimeGlance: parse error", err);
            }
        }
        if (localEvents.length) {
            try {
                ICS.parse(localIcs(), w.start, w.end).events.forEach(function (e) {
                    var x = findLocal(e.uid.replace(/^local-/, ""));
                    e.local = true;
                    e.localId = x ? x.id : "";
                    e.color = (x && x.color) || accent;
                    e.calendar = i18n("This PC");
                    all.push(e);
                });
            } catch (err) { console.warn("TimeGlance: local events", err); }
        }
        if (cfg.showBirthdays) {
            var seen = {};
            all.forEach(function (e) { if (e.birthday) { e.color = birthdayColor; seen[dayKey(e.start) + "|" + e.title.toLowerCase()] = true; } });
            var icsBirthdays = all.filter(function (e) { return e.birthday; });
            BDAY.occurrences(vcardPeople.concat(manualPeople), w.start, w.end).forEach(function (b) {
                var k = dayKey(b.start), nm = b.title.toLowerCase();
                if (seen[k + "|" + nm]) return;
                var dup = icsBirthdays.some(function (e) {
                    return dayKey(e.start) === k && e.title.toLowerCase().indexOf(nm) >= 0;
                });
                if (dup) return;
                seen[k + "|" + nm] = true;
                b.color = birthdayColor;
                b.calendar = i18n("Birthdays");
                all.push(b);
            });
        } else {
            all = all.filter(function (e) { return !e.birthday; });
        }
        all.sort(function (a, b) {
            return a.start - b.start || (b.allDay - a.allDay) || (b.birthday ? 1 : 0) - (a.birthday ? 1 : 0)
                   || a.title.localeCompare(b.title);
        });
        var byDay = {};
        all.forEach(function (e) {
            var d = startOfDay(e.start);
            var lastMs = e.allDay ? e.end.getTime() - 1 : Math.max(e.end.getTime() - 1, e.start.getTime());
            for (var n = 0; n < 400 && d.getTime() <= lastMs; n++) {
                var k = dayKey(d);
                if (!byDay[k]) byDay[k] = [];
                byDay[k].push(e);
                d = addDays(d, 1);
            }
        });
        events = all;
        eventsByDay = byDay;
    }

    function shq(t) { return "'" + t.replace(/'/g, "'\\''") + "'"; }
    function loadBirthdays() {
        var path = (cfg.birthdaysFile || "").trim();
        if (!path || !cfg.showBirthdays) { vcardPeople = []; birthdayError = ""; return; }
        if (path.indexOf("file://") === 0) path = decodeURIComponent(path.substring(7));
        var cmd = path.indexOf("~/") === 0 ? "cat -- \"$HOME\"" + shq(path.substring(1)) : "cat -- " + shq(path);
        bdayCmd = cmd + " # " + Date.now();
        exec.connectSource(bdayCmd);
    }

    // ---- offline (this PC) events: stored in the widget config, expanded with the iCal engine
    function saveLocal(list) { Plasmoid.configuration.localEventsJson = JSON.stringify(list); }
    function findLocal(id) { return localEvents.filter(function (x) { return x.id === id; })[0] || null; }
    function icsEsc(t) { return String(t || "").replace(/\\/g, "\\\\").replace(/;/g, "\\;").replace(/,/g, "\\,").replace(/\n/g, "\\n"); }
    function localIcs() {
        var out = ["BEGIN:VCALENDAR"];
        localEvents.forEach(function (x) {
            if (!x.date) return;
            var ymd = x.date.replace(/-/g, "");
            out.push("BEGIN:VEVENT", "UID:local-" + x.id, "SUMMARY:" + icsEsc(x.title));
            if (x.location) out.push("LOCATION:" + icsEsc(x.location));
            if (x.allDay) {
                var p = x.date.split("-");
                var n = new Date(+p[0], +p[1] - 1, +p[2] + 1);
                out.push("DTSTART;VALUE=DATE:" + ymd,
                         "DTEND;VALUE=DATE:" + Qt.formatDate(n, "yyyyMMdd"));
            } else {
                var s = (x.start || "09:00").replace(":", ""), e = (x.end || x.start || "10:00").replace(":", "");
                out.push("DTSTART:" + ymd + "T" + s + "00");
                if (e > s) out.push("DTEND:" + ymd + "T" + e + "00");
                else out.push("DURATION:PT" + ((parseInt(e.substr(0, 2), 10) * 60 + parseInt(e.substr(2), 10)) + 1440
                              - (parseInt(s.substr(0, 2), 10) * 60 + parseInt(s.substr(2), 10))) + "M");
            }
            if (x.repeat && x.repeat !== "none") out.push("RRULE:FREQ=" + x.repeat.toUpperCase());
            out.push("END:VEVENT");
        });
        out.push("END:VCALENDAR");
        return out.join("\n");
    }

    function refresh() {
        loadBirthdays();
        var cals = calendars.filter(function (c) { return c.enabled !== false && c.url; });
        generation++;
        var gen = generation;
        if (!cals.length) {
            rawFeeds = [];
            feedErrors = [];
            loading = false;
            rebuild();
            return;
        }
        loading = true;
        var pending = cals.length;
        var feeds = [], errors = [];
        cals.forEach(function (cal) {
            var url = cal.url.trim().replace(/^webcals?:\/\//i, "https://");
            var xhr = new XMLHttpRequest();
            xhr.timeout = 15000;
            xhr.ontimeout = function () {
                if (gen !== generation) return;
                errors.push((cal.name || i18n("Calendar")) + ": " + i18n("timed out"));
                var old = rawFeeds.filter(function (f) { return f.cal.url === cal.url; })[0];
                if (old) feeds.push({ cal: cal, text: old.text });
                pending--;
                if (pending === 0) {
                    rawFeeds = feeds;
                    feedErrors = errors;
                    loading = false;
                    lastUpdate = new Date();
                    rebuild();
                    retryTimer.running = errors.length > 0;
                }
            };
            xhr.onreadystatechange = function () {
                if (xhr.readyState !== XMLHttpRequest.DONE) return;
                if (gen !== generation) return;
                if (xhr.status === 200 && xhr.responseText.indexOf("BEGIN:VCALENDAR") >= 0) {
                    feeds.push({ cal: cal, text: xhr.responseText });
                } else {
                    var why = xhr.status === 0 ? i18n("offline or unreachable")
                            : xhr.status === 200 ? i18n("not an iCal feed")
                            : xhr.status === 404 ? i18n("not found – was the secret address reset?")
                            : "HTTP " + xhr.status;
                    errors.push((cal.name || i18n("Calendar")) + ": " + why);
                    // keep the last good copy of this feed
                    var old = rawFeeds.filter(function (f) { return f.cal.url === cal.url; })[0];
                    if (old) feeds.push({ cal: cal, text: old.text });
                }
                pending--;
                if (pending === 0) {
                    rawFeeds = feeds;
                    feedErrors = errors;
                    loading = false;
                    lastUpdate = new Date();
                    rebuild();
                    retryTimer.running = errors.length > 0;
                }
            };
            xhr.open("GET", url);
            xhr.send();
        });
    }

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            if (source !== root.bdayCmd) return;
            if (data["exit code"] === 0) {
                root.vcardPeople = BDAY.parseVCards(data.stdout || "");
                root.birthdayError = root.vcardPeople.length ? "" : i18n("No birthdays found in contacts file");
            } else {
                root.vcardPeople = [];
                root.birthdayError = i18n("Can't read contacts file");
            }
            root.rebuild();
        }
    }

    // ------------------------------------------------------------ timers --
    Timer {
        interval: (root.cfg.showSeconds || root.expanded) ? 1000 : Math.max(500, 60000 - (root.now.getTime() % 60000) + 50)
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }
    Timer {
        id: refreshTimer
        interval: Math.max(1, root.cfg.refreshMinutes) * 60000
        repeat: true
        running: root.calendars.length > 0
        onTriggered: root.refresh()
    }
    Timer {
        id: retryTimer
        interval: 60000
        onTriggered: root.refresh()
    }
    Timer {             // coalesce rapid config edits
        id: refreshSoon
        interval: 400
        onTriggered: root.refresh()
    }

    onTodayKeyChanged: {
        if (!expanded) goToday();
        rebuild();
    }
    onDisplayedMonthChanged: {
        var w = neededWindow();
        if (w.start.getTime() < windowStartMs || w.end.getTime() > windowEndMs) rebuild();
    }
    onExpandedChanged: {
        if (!expanded) {
            goToday();
        } else if (calendars.length && Date.now() - lastUpdate.getTime() > 2 * 60000) {
            refresh();   // e.g. after resume from sleep
        }
    }
    Connections {
        target: Plasmoid.configuration
        function onCalendarsJsonChanged() { refreshSoon.restart(); }
        function onAgendaDaysChanged() { root.rebuild(); }
        function onBirthdaysManualChanged() { root.rebuild(); }
        function onLocalEventsJsonChanged() { root.rebuild(); }
        function onBirthdayColorChanged() { root.rebuild(); }
        function onShowBirthdaysChanged() { root.loadBirthdays(); root.rebuild(); }
        function onBirthdaysFileChanged() { root.loadBirthdays(); }
    }
    Component.onCompleted: refresh()

    // ------------------------------------------------------ presentation --
    Plasmoid.icon: "preferences-system-time"
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground
    toolTipTextFormat: Text.PlainText
    toolTipMainText: Qt.locale().toString(now, "dddd, d MMMM yyyy")
    readonly property var todayBirthdays: eventsOn(todayKey).filter(function (e) { return e.birthday; })
    toolTipSubText: {
        var lines = [];
        todayBirthdays.forEach(function (b) {
            lines.push("🎂 " + b.title + (b.age ? " (" + b.age + ")" : ""));
        });
        if (nextEvent) {
            var s = nextEvent.start.getTime() - now.getTime();
            lines.push(s <= 0 ? i18n("Now: %1 (ends in %2)", nextEvent.title, relative(nextEvent.end - now))
                              : i18n("Next: %1 in %2", nextEvent.title, relative(s)));
        } else if (calendars.length) lines.push(i18n("No upcoming events"));
        return lines.join("\n");
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Refresh Calendars")
            icon.name: "view-refresh"
            onTriggered: root.refresh()
        },
        PlasmaCore.Action {
            text: i18n("Open Google Calendar")
            icon.name: "internet-web-browser"
            onTriggered: root.openGoogle(root.now)
        }
    ]

    compactRepresentation: CompactClock { app: root }
    fullRepresentation: FullView { app: root }
}
