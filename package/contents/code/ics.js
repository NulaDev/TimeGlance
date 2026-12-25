.pragma library

/*
 * TimeGlance – minimal iCalendar (RFC 5545) reader.
 * Handles: line folding, escaped text, all-day + timed events, UTC / TZID /
 * floating times (with VTIMEZONE rules), DURATION, RRULE (DAILY, WEEKLY,
 * MONTHLY, YEARLY with INTERVAL, COUNT, UNTIL, BYDAY, BYMONTHDAY, BYMONTH,
 * BYSETPOS), RDATE, EXDATE, RECURRENCE-ID overrides and cancelled events.
 *
 * Internally a "wall" time is the clock reading in the event's own zone,
 * stored as milliseconds via Date.UTC(...) so date arithmetic never hits DST.
 */

var DAY = 86400000;
var WD = { SU: 0, MO: 1, TU: 2, WE: 3, TH: 4, FR: 5, SA: 6 };

// ---------------------------------------------------------------- parsing --

function unfold(text) {
    return text.replace(/\r\n/g, "\n").replace(/\r/g, "\n").replace(/\n[ \t]/g, "");
}

function unescapeText(v) {
    return v.replace(/\\([\\;,nN])/g, function (m, c) {
        return (c === "n" || c === "N") ? "\n" : c;
    });
}

function parseLine(line) {
    var inQ = false, colon = -1;
    for (var i = 0; i < line.length; i++) {
        var c = line.charAt(i);
        if (c === '"') inQ = !inQ;
        else if (c === ":" && !inQ) { colon = i; break; }
    }
    if (colon < 0) return null;
    var head = line.substring(0, colon);
    var value = line.substring(colon + 1);
    var parts = [], cur = "";
    inQ = false;
    for (var j = 0; j < head.length; j++) {
        var ch = head.charAt(j);
        if (ch === '"') { inQ = !inQ; continue; }
        if (ch === ";" && !inQ) { parts.push(cur); cur = ""; continue; }
        cur += ch;
    }
    parts.push(cur);
    var params = {};
    for (var k = 1; k < parts.length; k++) {
        var eq = parts[k].indexOf("=");
        if (eq > 0) params[parts[k].substring(0, eq).toUpperCase()] = parts[k].substring(eq + 1);
    }
    return { name: parts[0].toUpperCase(), params: params, value: value };
}

// Builds a tree of components: { type, props: {NAME: [ {params,value} ]}, children: [] }
function parseComponents(text) {
    var lines = unfold(text).split("\n");
    var root = { type: "ROOT", props: {}, children: [] };
    var stack = [root];
    for (var i = 0; i < lines.length; i++) {
        if (!lines[i]) continue;
        var p = parseLine(lines[i]);
        if (!p) continue;
        var top = stack[stack.length - 1];
        if (p.name === "BEGIN") {
            var comp = { type: p.value.toUpperCase().trim(), props: {}, children: [] };
            top.children.push(comp);
            stack.push(comp);
        } else if (p.name === "END") {
            if (stack.length > 1) stack.pop();
        } else {
            if (!top.props[p.name]) top.props[p.name] = [];
            top.props[p.name].push({ params: p.params, value: p.value });
        }
    }
    return root;
}

function prop(comp, name) {
    var a = comp.props[name];
    return a && a.length ? a[0] : null;
}

function textProp(comp, name) {
    var p = prop(comp, name);
    return p ? unescapeText(p.value) : "";
}

// "20261130" / "20261130T101500" / "20261130T101500Z"
function parseDateValue(value, params) {
    var v = (value || "").trim();
    var m = /^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$/.exec(v);
    if (!m) return null;
    var dateOnly = !m[4] || (params && params.VALUE === "DATE");
    var wall = Date.UTC(+m[1], +m[2] - 1, +m[3],
                        dateOnly ? 0 : +m[4], dateOnly ? 0 : +m[5], dateOnly ? 0 : +(m[6] || 0));
    return {
        wall: wall,
        dateOnly: dateOnly,
        utc: !!m[7],
        tzid: (params && params.TZID) ? params.TZID : null
    };
}

function parseOffset(s) {          // "+0100" / "-0530" / "+010000"
    var m = /^([+-])(\d{2})(\d{2})(\d{2})?$/.exec((s || "").trim());
    if (!m) return 0;
    var ms = ((+m[2]) * 3600 + (+m[3]) * 60 + (+(m[4] || 0))) * 1000;
    return m[1] === "-" ? -ms : ms;
}

function parseDuration(s) {        // "P1D", "PT1H30M", "-PT15M", "P2W"
    var m = /^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/.exec((s || "").trim());
    if (!m) return 0;
    var ms = (+(m[2] || 0)) * 7 * DAY + (+(m[3] || 0)) * DAY +
             (+(m[4] || 0)) * 3600000 + (+(m[5] || 0)) * 60000 + (+(m[6] || 0)) * 1000;
    return m[1] === "-" ? -ms : ms;
}

function parseRRule(s) {
    var r = { freq: null, interval: 1, count: 0, until: null,
              byday: [], bymonthday: [], bymonth: [], bysetpos: [], wkst: 1 };
    var parts = s.split(";");
    for (var i = 0; i < parts.length; i++) {
        var kv = parts[i].split("=");
        if (kv.length < 2) continue;
        var k = kv[0].toUpperCase(), v = kv[1].toUpperCase();
        if (k === "FREQ") r.freq = v;
        else if (k === "INTERVAL") r.interval = Math.max(1, parseInt(v, 10) || 1);
        else if (k === "COUNT") r.count = parseInt(v, 10) || 0;
        else if (k === "UNTIL") r.until = parseDateValue(v, null);
        else if (k === "WKST" && WD[v] !== undefined) r.wkst = WD[v];
        else if (k === "BYDAY") {
            v.split(",").forEach(function (d) {
                var mm = /^([+-]?\d{1,2})?(SU|MO|TU|WE|TH|FR|SA)$/.exec(d.trim());
                if (mm) r.byday.push({ n: mm[1] ? parseInt(mm[1], 10) : 0, wd: WD[mm[2]] });
            });
        }
        else if (k === "BYMONTHDAY") r.bymonthday = v.split(",").map(function (x) { return parseInt(x, 10); }).filter(isFinite);
        else if (k === "BYMONTH") r.bymonth = v.split(",").map(function (x) { return parseInt(x, 10); }).filter(isFinite);
        else if (k === "BYSETPOS") r.bysetpos = v.split(",").map(function (x) { return parseInt(x, 10); }).filter(isFinite);
    }
    return r.freq ? r : null;
}

// ------------------------------------------------------------- time zones --

function daysInMonth(y, m0) { return new Date(Date.UTC(y, m0 + 1, 0)).getUTCDate(); }

// n-th weekday (n>0 from start, n<0 from end) of a month, returns day of month or 0
function nthWeekday(y, m0, n, wd) {
    var dim = daysInMonth(y, m0);
    if (n > 0) {
        var first = new Date(Date.UTC(y, m0, 1)).getUTCDay();
        var d = 1 + ((wd - first + 7) % 7) + (n - 1) * 7;
        return d <= dim ? d : 0;
    } else {
        var last = new Date(Date.UTC(y, m0, dim)).getUTCDay();
        var d2 = dim - ((last - wd + 7) % 7) + (n + 1) * 7;
        return d2 >= 1 ? d2 : 0;
    }
}

function buildZones(root) {
    var zones = {};
    var cal = root.children.filter(function (c) { return c.type === "VCALENDAR"; })[0] || root;
    cal.children.forEach(function (tz) {
        if (tz.type !== "VTIMEZONE") return;
        var id = textProp(tz, "TZID");
        var rules = [];
        tz.children.forEach(function (sub) {
            if (sub.type !== "STANDARD" && sub.type !== "DAYLIGHT") return;
            var ds = prop(sub, "DTSTART");
            var rr = prop(sub, "RRULE");
            var rdates = [];
            (sub.props.RDATE || []).forEach(function (p) {
                p.value.split(",").forEach(function (x) {
                    var d = parseDateValue(x, null); if (d) rdates.push(d.wall);
                });
            });
            rules.push({
                start: ds ? parseDateValue(ds.value, null).wall : 0,
                to: parseOffset((prop(sub, "TZOFFSETTO") || {}).value),
                from: parseOffset((prop(sub, "TZOFFSETFROM") || {}).value),
                rrule: rr ? parseRRule(rr.value) : null,
                rdates: rdates
            });
        });
        if (id && rules.length) zones[id] = rules;
    });
    return zones;
}

// Offset (ms east of UTC) in effect at the given wall time in a VTIMEZONE.
function zoneOffset(rules, wall) {
    var y = new Date(wall).getUTCFullYear();
    var best = null, bestT = -Infinity, earliest = null;
    rules.forEach(function (r) {
        if (!earliest || r.start < earliest.start) earliest = r;
        var cands = [r.start].concat(r.rdates);
        if (r.rrule && r.rrule.freq === "YEARLY") {
            var sd = new Date(r.start);
            var months = r.rrule.bymonth.length ? r.rrule.bymonth : [sd.getUTCMonth() + 1];
            for (var yy = y - 1; yy <= y; yy++) {
                months.forEach(function (mo) {
                    var day = sd.getUTCDate();
                    if (r.rrule.byday.length) day = nthWeekday(yy, mo - 1, r.rrule.byday[0].n || 1, r.rrule.byday[0].wd);
                    else if (r.rrule.bymonthday.length) day = r.rrule.bymonthday[0];
                    if (day > 0) cands.push(Date.UTC(yy, mo - 1, day, sd.getUTCHours(), sd.getUTCMinutes()));
                });
            }
        }
        cands.forEach(function (t) {
            if (t >= r.start && t <= wall && t > bestT) { bestT = t; best = r; }
        });
    });
    if (best) return best.to;
    return earliest ? earliest.from : 0;
}

// Convert a wall time to a real epoch ms.
function makeResolver(zones) {
    return function (wall, tzid, utc, dateOnly) {
        if (utc) return wall;
        var d = new Date(wall);
        if (dateOnly || !tzid || !zones[tzid]) {
            // floating / all-day / unknown zone → user's local zone
            return new Date(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate(),
                            d.getUTCHours(), d.getUTCMinutes(), d.getUTCSeconds()).getTime();
        }
        return wall - zoneOffset(zones[tzid], wall);
    };
}

// -------------------------------------------------------------- recurrence --

function withTime(y, m0, d, ref) {
    var r = new Date(ref);
    return Date.UTC(y, m0, d, r.getUTCHours(), r.getUTCMinutes(), r.getUTCSeconds());
}

function candidatesFor(rule, start, k) {
    var sd = new Date(start);
    var out = [];
    var y, m0, i;
    if (rule.freq === "DAILY") {
        out.push(start + k * rule.interval * DAY);
    } else if (rule.freq === "WEEKLY") {
        var p = start + k * rule.interval * 7 * DAY;
        var dow = new Date(p).getUTCDay();
        var weekStart = p - ((dow - rule.wkst + 7) % 7) * DAY;
        if (rule.byday.length) {
            for (i = 0; i < 7; i++) {
                var t = weekStart + i * DAY;
                var wd = new Date(t).getUTCDay();
                if (rule.byday.some(function (b) { return b.wd === wd; })) out.push(t);
            }
        } else out.push(p);
    } else if (rule.freq === "MONTHLY") {
        var mi = sd.getUTCMonth() + k * rule.interval;
        y = sd.getUTCFullYear() + Math.floor(mi / 12);
        m0 = ((mi % 12) + 12) % 12;
        monthCandidates(rule, y, m0, sd, start, out);
    } else if (rule.freq === "YEARLY") {
        y = sd.getUTCFullYear() + k * rule.interval;
        var months = rule.bymonth.length ? rule.bymonth.map(function (x) { return x - 1; }) : [sd.getUTCMonth()];
        months.forEach(function (mm) { monthCandidates(rule, y, mm, sd, start, out); });
    }
    out.sort(function (a, b) { return a - b; });
    // generic BY* filters (limit semantics)
    out = out.filter(function (t) {
        var dt = new Date(t);
        if (rule.bymonth.length && rule.bymonth.indexOf(dt.getUTCMonth() + 1) < 0) return false;
        if (rule.freq === "DAILY" && rule.byday.length &&
            !rule.byday.some(function (b) { return b.wd === dt.getUTCDay(); })) return false;
        if (rule.freq === "DAILY" && rule.bymonthday.length &&
            rule.bymonthday.indexOf(dt.getUTCDate()) < 0) return false;
        return true;
    });
    if (rule.bysetpos.length && out.length) {
        var sel = [];
        rule.bysetpos.forEach(function (pos) {
            var idx = pos > 0 ? pos - 1 : out.length + pos;
            if (idx >= 0 && idx < out.length) sel.push(out[idx]);
        });
        out = sel.sort(function (a, b) { return a - b; });
    }
    return out;
}

function monthCandidates(rule, y, m0, sd, start, out) {
    var dim = daysInMonth(y, m0);
    var days = [];
    if (rule.bymonthday.length) {
        rule.bymonthday.forEach(function (md) {
            var d = md > 0 ? md : dim + md + 1;
            if (d >= 1 && d <= dim) days.push(d);
        });
        if (rule.byday.length) {
            days = days.filter(function (d) {
                var wd = new Date(Date.UTC(y, m0, d)).getUTCDay();
                return rule.byday.some(function (b) { return b.wd === wd; });
            });
        }
    } else if (rule.byday.length) {
        rule.byday.forEach(function (b) {
            if (b.n) {
                var d = nthWeekday(y, m0, b.n, b.wd);
                if (d) days.push(d);
            } else {
                for (var d2 = 1; d2 <= dim; d2++)
                    if (new Date(Date.UTC(y, m0, d2)).getUTCDay() === b.wd) days.push(d2);
            }
        });
    } else {
        if (sd.getUTCDate() <= dim) days.push(sd.getUTCDate());
        else if (rule.leapFallback) days.push(dim);      // 29 Feb birthdays → 28 Feb
    }
    days.forEach(function (d) { out.push(withTime(y, m0, d, start)); });
}

// Returns sorted wall times of occurrences (start inclusive) up to winEndWall.
function expand(rule, start, winStartWall, winEndWall, untilReal, toReal) {
    var res = [];
    var produced = 0;
    var k = 0;
    if (!rule.count) {      // jump close to the window when we do not need to count
        var sd = new Date(start), ws = new Date(winStartWall);
        var skip = 0;
        if (rule.freq === "DAILY") skip = Math.floor((winStartWall - start) / (rule.interval * DAY));
        else if (rule.freq === "WEEKLY") skip = Math.floor((winStartWall - start) / (rule.interval * 7 * DAY));
        else if (rule.freq === "MONTHLY")
            skip = Math.floor(((ws.getUTCFullYear() - sd.getUTCFullYear()) * 12 + ws.getUTCMonth() - sd.getUTCMonth()) / rule.interval);
        else if (rule.freq === "YEARLY")
            skip = Math.floor((ws.getUTCFullYear() - sd.getUTCFullYear()) / rule.interval);
        k = Math.max(0, skip - 2);
    }
    for (var guard = 0; guard < 6000; guard++, k++) {
        var c = candidatesFor(rule, start, k);
        var stop = false;
        for (var i = 0; i < c.length; i++) {
            var t = c[i];
            if (t < start) continue;
            if (untilReal !== null && toReal(t) > untilReal) { stop = true; break; }
            if (t > winEndWall) { stop = true; break; }
            produced++;
            res.push(t);
            if (rule.count && produced >= rule.count) { stop = true; break; }
        }
        if (stop) break;
        // safety: candidates for this period are all past the window
        if (!c.length && guard > 1200) break;
    }
    return res;
}

var BIRTHDAY_RE = /birthday|b-day|rođendan|rodjendan|рођендан|geburtstag|cumpleaños|anniversaire|compleanno/i;
function isBirthday(c) {
    var cat = (textProp(c, "CATEGORIES") || "").toUpperCase();
    if (cat.indexOf("BIRTHDAY") >= 0) return true;
    if (prop(c, "X-GOOGLE-EVENT-TYPE") && /birthday/i.test(prop(c, "X-GOOGLE-EVENT-TYPE").value)) return true;
    return BIRTHDAY_RE.test(textProp(c, "SUMMARY"));
}

// -------------------------------------------------------------- public API --

/*
 * parse(text, windowStart: Date, windowEnd: Date)
 *  → { name: String, events: [ { uid, title, location, description, start: Date,
 *                                end: Date, allDay: bool } ] }
 */
function parse(text, windowStart, windowEnd) {
    var root = parseComponents(text);
    var cal = root.children.filter(function (c) { return c.type === "VCALENDAR"; })[0] || root;
    var zones = buildZones(root);
    var toRealFull = makeResolver(zones);
    var winS = windowStart.getTime(), winE = windowEnd.getTime();
    var winSW = Date.UTC(windowStart.getFullYear(), windowStart.getMonth(), windowStart.getDate()) - 2 * DAY;
    var winEW = Date.UTC(windowEnd.getFullYear(), windowEnd.getMonth(), windowEnd.getDate()) + 2 * DAY;

    var masters = [], overrides = {};
    cal.children.forEach(function (c) {
        if (c.type !== "VEVENT") return;
        var rid = prop(c, "RECURRENCE-ID");
        if (rid) {
            var uid = textProp(c, "UID");
            if (!overrides[uid]) overrides[uid] = [];
            overrides[uid].push(c);
        }
        masters.push(c);
    });

    function keyOf(dv) {
        return dv.dateOnly ? "D" + dv.wall : "T" + toRealFull(dv.wall, dv.tzid, dv.utc, false);
    }

    var events = [];
    function emit(c, realStart, realEnd, allDay) {
        if (realEnd < realStart) realEnd = realStart;
        var overlaps = allDay ? (realEnd > winS && realStart < winE)
                              : (realEnd >= winS && realStart < winE);
        if (!overlaps) return;
        events.push({
            uid: textProp(c, "UID"),
            title: textProp(c, "SUMMARY") || "(no title)",
            location: textProp(c, "LOCATION"),
            description: textProp(c, "DESCRIPTION"),
            start: new Date(realStart),
            end: new Date(realEnd),
            allDay: allDay,
            birthday: allDay && isBirthday(c)
        });
    }

    masters.forEach(function (c) {
        if ((textProp(c, "STATUS") || "").toUpperCase() === "CANCELLED") return;
        var dsP = prop(c, "DTSTART");
        if (!dsP) return;
        var ds = parseDateValue(dsP.value, dsP.params);
        if (!ds) return;
        var allDay = ds.dateOnly;
        var toReal = function (w) { return toRealFull(w, ds.tzid, ds.utc, allDay); };

        var durWall;
        var deP = prop(c, "DTEND");
        var de = deP ? parseDateValue(deP.value, deP.params) : null;
        if (de) {
            // compare in wall terms of the start zone (handles differing TZIDs reasonably)
            if (allDay || (de.tzid === ds.tzid && de.utc === ds.utc)) durWall = de.wall - ds.wall;
            else durWall = toRealFull(de.wall, de.tzid, de.utc, de.dateOnly) - toReal(ds.wall);
        } else if (prop(c, "DURATION")) {
            durWall = parseDuration(prop(c, "DURATION").value);
        } else durWall = allDay ? DAY : 0;

        var occurrence = function (w) {
            if (allDay) emit(c, toReal(w), toReal(w + durWall), true);
            else emit(c, toReal(w), toReal(w + durWall), false);
        };

        var rrP = prop(c, "RRULE");
        var isOverride = !!prop(c, "RECURRENCE-ID");
        if (!rrP || isOverride) { occurrence(ds.wall); return; }

        var rule = parseRRule(rrP.value);
        if (!rule) { occurrence(ds.wall); return; }
        if (rule.freq === "YEARLY" && allDay && isBirthday(c)) rule.leapFallback = true;

        var untilReal = null;
        if (rule.until) {
            untilReal = rule.until.utc ? rule.until.wall
                      : toRealFull(rule.until.dateOnly ? rule.until.wall + DAY - 1 : rule.until.wall,
                                   ds.tzid, false, false);
        }

        var excluded = {};
        (c.props.EXDATE || []).forEach(function (p) {
            p.value.split(",").forEach(function (x) {
                var d = parseDateValue(x, p.params);
                if (!d) return;
                if (allDay || d.dateOnly) excluded["D" + Date.UTC(new Date(d.wall).getUTCFullYear(),
                                                            new Date(d.wall).getUTCMonth(),
                                                            new Date(d.wall).getUTCDate())] = true;
                else excluded[keyOf(d)] = true;
            });
        });
        var uid = textProp(c, "UID");
        (overrides[uid] || []).forEach(function (o) {
            var rp = prop(o, "RECURRENCE-ID");
            var d = parseDateValue(rp.value, rp.params);
            if (d) excluded[keyOf({ wall: d.wall, tzid: d.tzid || ds.tzid, utc: d.utc, dateOnly: d.dateOnly })] = true;
        });

        var walls = expand(rule, ds.wall, winSW - Math.max(durWall, 0), winEW, untilReal, toReal);
        (c.props.RDATE || []).forEach(function (p) {
            p.value.split(",").forEach(function (x) {
                var d = parseDateValue(x, p.params);
                if (d) walls.push(d.wall);
            });
        });
        walls.forEach(function (w) {
            var key = allDay ? "D" + w : "T" + toReal(w);
            if (excluded[key]) return;
            if (!allDay) {
                var dd = new Date(w);
                if (excluded["D" + Date.UTC(dd.getUTCFullYear(), dd.getUTCMonth(), dd.getUTCDate())]) return;
            }
            occurrence(w);
        });
    });

    events.sort(function (a, b) {
        return a.start - b.start || (b.allDay - a.allDay) || a.title.localeCompare(b.title);
    });
    var name = textProp(cal, "X-WR-CALNAME");
    return { name: name, events: events };
}
