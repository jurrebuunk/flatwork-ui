.pragma library
// Menu rows are lists of tokens, written like the design's VARIANTS tables:
// a string token may start with a prefix that sets its look —
//   a: accent  m: muted  e: error  w: warning  g: good (charging)
//   M: Ma: Mm: Mw: Me: Mg:  IBM Plex Mono 13px meters (with a colour)
//   L:  64px muted field label
//   C: Ct: Cm: Cw: Ch: Cs:  calendar cells (day, today, other month,
//                           current week, weekday header, week number)
// "~" is a flexible spacer. Buttons, inputs and text that comes from the
// system (network names, notification text) are objects, so a name such as
// "m:foo" is never parsed as a prefix.

var PREFIX = /^(Ma|Mm|Mw|Me|Mg|Ct|Cm|Cw|Ch|Cs|a|m|e|w|g|M|L|C):/;

function parse(token) {
    if (typeof token !== "string") return token;
    if (token === "~") return { kind: "spacer" };
    var match = token.match(PREFIX);
    var k = match ? match[1] : "";
    var t = { kind: "span", text: match ? token.slice(match[0].length) : token, tone: "" };
    if ("amewg".indexOf(k) >= 0 && k.length === 1) t.tone = k;
    if (k[0] === "M") { t.mono = true; t.tone = k.length > 1 ? k[1] : ""; }
    if (k === "L") { t.label = true; t.tone = "m"; }
    if (k[0] === "C") t.cal = k.length > 1 ? k[1] : "d";
    return t;
}

// Plain text that must not be parsed; `fill` lets it take the free width and elide.
function text(value, tone, fill) { return { kind: "span", text: String(value), tone: tone || "", fill: !!fill }; }

// opts: on (toggle/choice is on), tone ("w"/"e"), enabled (default true)
function btn(label, act, opts) {
    var o = opts || {};
    return { kind: "button", text: label, act: act, on: !!o.on, tone: o.tone || "", enabled: o.enabled !== false };
}

// opts: password, reveal, submit (Enter), autofocus
function input(key, opts) {
    var o = opts || {};
    return { kind: "input", key: key, password: !!o.password, reveal: !!o.reveal, submit: o.submit || null, autofocus: !!o.autofocus };
}

function row(tokens, opts) {
    var o = opts || {};
    return { t: tokens.map(parse), sep: !!o.sep, sel: !!o.sel, busy: !!o.busy, act: o.act || null };
}

function meter(fraction, cells) {
    var filled = Math.max(0, Math.min(cells, Math.round((fraction || 0) * cells)));
    return "[" + "#".repeat(filled) + "-".repeat(cells - filled) + "]";
}

function duration(minutes) {
    if (minutes === null || minutes === undefined || isNaN(minutes)) return "—";
    minutes = Math.max(0, Math.round(minutes));
    var h = Math.floor(minutes / 60), m = minutes % 60;
    return h > 0 ? h + "h" + (m < 10 ? "0" : "") + m + "m" : m + "m";
}

function gib(value) { return (Math.round((value || 0) * 10) / 10).toFixed(1).replace(/\.0$/, "") + "Gi"; }

function bytes(value) {
    if (value >= 1073741824) return (value / 1073741824).toFixed(1) + "Gi";
    return Math.round(value / 1048576) + "Mi";
}

function pad(value, width) { var s = String(value); while (s.length < width) s = " " + s; return s; }

function hhmm(date) {
    function two(n) { return (n < 10 ? "0" : "") + n; }
    return two(date.getHours()) + ":" + two(date.getMinutes());
}
