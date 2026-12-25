.pragma library

/*
 * Birthdays from a Google Contacts vCard export (.vcf) and from a hand-written
 * list ("Name; 05.03.1990" or "Name; 05.03." per line).
 */

// → {y: Number|null, m: 1-12, d: 1-31} or null
function parseDateStr(s) {
    s = (s || "").trim();
    var m;
    if ((m = /^(\d{4})-?(\d{2})-?(\d{2})/.exec(s))) return mk(+m[1], +m[2], +m[3]);
    if ((m = /^--(\d{2})-?(\d{2})/.exec(s))) return mk(null, +m[1], +m[2]);
    if ((m = /^(\d{1,2})[.\/-](\d{1,2})\.?(?:[.\/-]?(\d{4}))?\.?$/.exec(s))) return mk(m[3] ? +m[3] : null, +m[2], +m[1]);
    return null;
}
function mk(y, mo, d) {
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    if (y !== null && (y < 1800 || y > 2200)) y = null;   // placeholder years
    return { y: y, m: mo, d: d };
}

function unescapeV(v) {
    return v.replace(/\\([\\;,nN])/g, function (a, c) { return (c === "n" || c === "N") ? " " : c; });
}

function parseVCards(text) {
    var out = [];
    var lines = text.replace(/\r\n/g, "\n").replace(/\r/g, "\n").replace(/\n[ \t]/g, "").split("\n");
    var fn = "", n = "", bday = null;
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i];
        var colon = line.indexOf(":");
        if (colon < 0) continue;
        var head = line.substring(0, colon).toUpperCase();
        var name = head.split(";")[0];
        var dot = name.indexOf(".");             // "item1.BDAY"
        if (dot >= 0) name = name.substring(dot + 1);
        var value = line.substring(colon + 1);
        if (name === "BEGIN") { fn = ""; n = ""; bday = null; }
        else if (name === "FN") fn = unescapeV(value).trim();
        else if (name === "N") {
            var p = value.split(";");
            n = ((p[1] || "") + " " + (p[0] || "")).trim();
        }
        else if (name === "BDAY") bday = parseDateStr(value);
        else if (name === "END" && bday) {
            var who = fn || n;
            if (who) out.push({ name: who, y: bday.y, m: bday.m, d: bday.d });
        }
    }
    return out;
}

function parseManual(text) {
    var out = [];
    (text || "").split("\n").forEach(function (line) {
        var m = /^(.+?)[;,\t]\s*([0-9.\/-]+)\s*$/.exec(line.trim());
        if (!m) return;
        var d = parseDateStr(m[2]);
        if (d) out.push({ name: m[1].trim(), y: d.y, m: d.m, d: d.d });
    });
    return out;
}

function isLeap(y) { return (y % 4 === 0 && y % 100 !== 0) || y % 400 === 0; }

// Expand into all-day events overlapping [winStart, winEnd)
function occurrences(people, winStart, winEnd) {
    var res = [];
    for (var y = winStart.getFullYear(); y <= winEnd.getFullYear(); y++) {
        people.forEach(function (p) {
            var d = p.d;
            if (p.m === 2 && d === 29 && !isLeap(y)) d = 28;
            var s = new Date(y, p.m - 1, d);
            if (s >= winEnd || s.getTime() + 86400000 <= winStart.getTime()) return;
            var age = (p.y && y - p.y > 0) ? y - p.y : 0;
            res.push({
                uid: "bday-" + p.name + "-" + y,
                title: p.name,
                location: "",
                description: "",
                start: s,
                end: new Date(y, p.m - 1, d + 1),
                allDay: true,
                birthday: true,
                age: age
            });
        });
    }
    return res;
}
