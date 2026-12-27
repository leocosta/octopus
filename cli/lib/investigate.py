"""octopus investigate — was this an attack? The deterministic half.

    python3 -I investigate.py run --out <dir> --title <t> [options] <file>...
    python3 -I investigate.py check <dir>            validate hypotheses.json
    python3 -I investigate.py reveal <dir> <pseudonym>

`run` reads the exports, finds behaviour that stands out, looks just as hard for
an innocent explanation, and writes findings.json and identities.json. No model
is involved, and nothing it writes to findings.json names a real client.
"""

import argparse
import collections
import datetime
import itertools
import json
import os
import re
import sys
import tempfile
import zoneinfo

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # -I leaves it out
import investigate_accounts as accounts                           # noqa: E402
import investigate_checks as checks                               # noqa: E402
import investigate_events as ev                                   # noqa: E402
import investigate_links as links                                 # noqa: E402
import investigate_origins as origins                             # noqa: E402
import investigate_slow as slow                                   # noqa: E402
import investigate_story as story                                 # noqa: E402
import investigate_tables as tables                               # noqa: E402
import investigate_wide as wide                                   # noqa: E402

DEFAULTS = {"window_minutes": 5, "repeat": 30, "distinct": 30, "sources_per_account": 10,
            "failures": 5, "baseline_ratio": 10,
            "app_failed_logins": 30, "app_missing_routes": 30, "app_registrations": 30,
            "account_new_routes": 3, "limit_evasion": 2, "slow_window_hours": 24, "slow_accounts": 10}
MAX_SIGNALS = 40
MAX_SWEEPS = 5               # scans that found nothing shown as evidence
MAX_LOOKUPS = 2000           # names tried per quoted text
CITED = 8                    # events quoted per signal
FAILURE_GAP = 3600           # failures further apart are not one run
MIN_REGULAR = 20             # intervals needed to call a series regular

ATTACK, INCONCLUSIVE, LEGITIMATE = "likely attack", "inconclusive", "likely legitimate"
LABELS = {
    "brute-force": "Same call repeated by one client",
    "enumeration": "One client walking through many resources",
    "credential-stuffing": "One origin trying many accounts",
    "distributed-brute-force": "One account failing from many addresses",
    "resource-burst": "One client across many different routes",
    "success-after-failures": "Login succeeded after a run of failures",
    slow.STUFFING: "One origin slowly trying many accounts",
    slow.DISTRIBUTED: "One account slowly failing from many addresses",
    slow.WALK: "One client slowly walking through resources",
    wide.LOGINS: "Failed logins from many addresses at once",
    wide.ROUTES: "Many addresses asking for routes that do not exist",
    wide.SIGNUPS: "Many sign-ups at once",
    links.EVASION: "Limited client going on from other addresses",
    accounts.NAME: "Known account behaving unlike itself",
    "known-tool": "User agent of a known attack tool",
}


# --- sliding window ---------------------------------------------------------

class Window:
    """Events of one group inside a moving time window; remembers its busiest
    moment, by number of events or by number of distinct values."""

    def __init__(self, seconds, distinct):
        self.seconds, self.distinct = seconds, distinct
        self.rows, self.values, self.outcomes = collections.deque(), collections.Counter(), collections.Counter()
        self.peak, self.total = None, 0
        self.gaps, self.mean, self.spread = 0, 0.0, 0.0
        self.last, self.after_error = None, 0

    def add(self, row, value):
        ts, outcome = row["ts"], row["outcome"]
        if self.last:
            self._interval(ts - self.last[0])
            self.after_error += self.last[1] == ev.SERVER_ERROR
        self.last = (ts, outcome)
        self.total += 1
        self.rows.append((ts, value, outcome))
        self.values[value] += 1
        self.outcomes[outcome] += 1
        while self.rows[0][0] < ts - self.seconds:
            _, old, old_outcome = self.rows.popleft()
            self.outcomes[old_outcome] -= 1
            self.values[old] -= 1
            if not self.values[old]:
                del self.values[old]
        size = len(self.values) if self.distinct else len(self.rows)
        if self.peak is None or size > self.peak["size"]:
            self.peak = {"size": size, "count": len(self.rows), "distinct": len(self.values),
                         "from": self.rows[0][0], "to": ts, "outcomes": +self.outcomes}

    def _interval(self, gap):
        self.gaps += 1
        delta = gap - self.mean
        self.mean += delta / self.gaps
        self.spread += delta * (gap - self.mean)

    def is_regular(self):
        if self.gaps < MIN_REGULAR or self.mean < 1:
            return False
        return (self.spread / self.gaps) ** 0.5 / self.mean <= 0.15


def share(outcomes, names):
    total = sum(outcomes.values())
    return sum(outcomes[n] for n in names) / total if total else 0.0


# --- detection --------------------------------------------------------------

class Detector:
    def __init__(self, db, limits, routes, period=0):
        self.db, self.limits, self.routes, self.period = db, limits, routes, period
        self.seconds = limits["window_minutes"] * 60
        self.signals = []

    def run(self):
        for kind in ("user", "session", "ip", "agent"):
            rows = self.db.execute(
                f"SELECT * FROM events WHERE {kind} IS NOT NULL AND period=? ORDER BY {kind}, ts, id", (self.period,))
            for value, events in itertools.groupby(rows, key=lambda r: r[kind]):
                self._client(kind, value, events)
        return self.signals

    def _limit(self, route, name):
        return self.routes.get(route, self.limits[name])

    def _client(self, kind, value, events):
        repeats, walks, routes = {}, {}, Window(self.seconds, True)
        accounts, sources = Window(self.seconds, True), Window(self.seconds, True)
        streaks = {}                              # one per login route
        for row in events:
            # On a login, the account is who is being tried, not who is trying.
            is_author = not (kind == "user" and row["is_auth"])
            if row["is_auth"]:
                step = (row["method"], row["route"])
                streaks[step] = self._login(kind, value, row, streaks.get(step))
                if kind in ("ip", "agent") and row["user"]:
                    accounts.add(row, row["user"])
                if kind == "user" and row["ip"] and row["outcome"] in ev.LOGIN_FAILED:
                    sources.add(row, row["ip"])
            if not is_author or kind == "agent" or not row["route"]:
                continue
            # Many people can share an address: behind one, count each apart.
            who = (row["user"] or row["session"]) if kind == "ip" and not row["is_auth"] else None
            call = (row["method"], row["route"])
            repeats.setdefault((*call, row["resource"], who), Window(self.seconds, False)).add(row, row["user"])
            if row["resource"]:
                walks.setdefault((*call, who), Window(self.seconds, True)).add(row, row["resource"])
            if who is None or kind != "ip":
                routes.add(row, row["route"])

        for (method, route, resource, who), window in repeats.items():
            if window.peak["size"] >= self._limit(route, "repeat"):
                self._add("brute-force", kind, value, window, route, method, resource=resource, who=who)
        for (method, route, who), window in walks.items():
            if window.peak["size"] >= self._limit(route, "distinct"):
                self._add("enumeration", kind, value, window, route, method, who=who)
        if routes.peak and routes.peak["size"] >= self.limits["distinct"]:
            self._add("resource-burst", kind, value, routes)
        if accounts.peak and accounts.peak["size"] >= self.limits["distinct"]:
            failed = share(accounts.peak["outcomes"], ev.LOGIN_FAILED)
            if kind == "ip" or failed >= 0.8:     # many people share a browser version
                self._add("credential-stuffing", kind, value, accounts)
        if sources.peak and sources.peak["size"] >= self.limits["sources_per_account"]:
            self._add("distributed-brute-force", kind, value, sources)

    def _login(self, kind, value, row, streak):
        """Track consecutive failed logins as [first, last, count, certain]; report
        a success that ends a run."""
        if kind not in ("user", "ip") or row["method"] in ("OPTIONS", "HEAD") or ev.NOT_A_LOGIN.search(row["route"] or ""):
            return streak
        if streak and row["ts"] - streak[1] > FAILURE_GAP:
            streak = None
        is_unclear = row["outcome"] == ev.UNCLEAR      # may be a failure or a success
        first, _, count, certain = streak or (row["ts"], 0, 0, 0)
        longer = [first, row["ts"], count + 1, certain + (not is_unclear)]
        if row["outcome"] in ev.LOGIN_FAILED and not (is_unclear and certain >= self.limits["failures"]):
            return longer
        # Loading the login page is a success too, but not a login.
        if row["outcome"] in (ev.SUCCESS, ev.UNCLEAR) and row["method"] != "GET":
            if streak and streak[2] >= self.limits["failures"]:
                same = next((s for s in self.signals if s["type"] == "success-after-failures"
                             and (s["kind"], s["value"]) == (kind, value)), None)
                if same:
                    same["logins"].append(row["id"])
                    same["to"] = row["ts"]
                    same["unclear"] &= is_unclear or certain < self.limits["failures"]
                else:
                    self.signals.append({
                        "type": "success-after-failures", "kind": kind, "value": value, "route": row["route"],
                        "method": row["method"], "size": streak[2], "limit": self.limits["failures"],
                        "count": streak[2] + 1, "distinct": 0, "total": streak[2] + 1,
                        "from": streak[0], "to": row["ts"], "logins": [row["id"]], "is_auth": 1, "unclear": is_unclear or certain < self.limits["failures"],
                        "outcomes": collections.Counter(), "resource": None, "who": None})
            return longer if is_unclear else None
        return streak

    def _add(self, name, kind, value, window, route=None, method=None, resource=None, who=None):
        peak = window.peak
        auth_route = bool(route and ev.AUTH.search(route)) or name in ("credential-stuffing", "distributed-brute-force")
        limit = {"brute-force": "repeat", "distributed-brute-force": "sources_per_account"}.get(name, "distinct")
        self.signals.append({
            "type": name, "kind": kind, "value": value, "route": route, "method": method, "resource": resource,
            "who": who, "size": peak["size"], "limit": self._limit(route, limit), "count": peak["count"],
            "distinct": peak["distinct"], "total": window.total, "from": peak["from"], "to": peak["to"],
            "outcomes": peak["outcomes"], "is_auth": auth_route, "regular": window.is_regular(),
            "interval": window.mean, "after_error": window.after_error / window.total})


# --- interpretation ---------------------------------------------------------

BEHAVIOUR = {"brute-force", "enumeration", "credential-stuffing", "distributed-brute-force", "resource-burst",
             wide.LOGINS, wide.ROUTES, wide.SIGNUPS, links.EVASION, *slow.FAST}


def where(signal, period=0):
    """SQL condition and values selecting the events of a signal's busiest window."""
    if "calls" in signal:                         # the signal names its own calls
        return signal["calls"]
    if signal["kind"] == "app":
        cond, args = wide.calls_of(signal["type"], period)
        return f"{cond} AND ts BETWEEN ? AND ?", [*args, signal["from"], signal["to"]]
    cond, args = [f"{signal['kind']}=?", "period=?", "ts BETWEEN ? AND ?"], \
                 [signal["value"], period, signal["from"], signal["to"]]
    if signal["route"]:
        cond.append("route=?")
        args.append(signal["route"])
    if signal["type"] == "brute-force":
        cond.append("resource IS ?")
        args.append(signal["resource"])
    if signal["who"]:
        cond.append("COALESCE(user, session)=?")
        args.append(signal["who"])
    if signal["type"] in ("credential-stuffing", "distributed-brute-force"):
        cond.append("is_auth=1")
    return " AND ".join(cond), args


def is_sequential(db, signal):
    """Most ids follow each other: someone is counting, not browsing."""
    cond, args = where(signal)
    ids = sorted({int(r[0]) for r in db.execute(
        f"SELECT DISTINCT resource FROM events WHERE {cond} LIMIT 5000", args)
        if re.fullmatch(r"[0-9]{1,18}", r[0] or "")})
    if len(ids) < 10 or len(ids) < 0.8 * min(signal["distinct"], 5000):
        return False
    return sum(b - a == 1 for a, b in zip(ids, ids[1:])) >= 0.8 * (len(ids) - 1)


def others_fail_too(db, signal):
    """Logins fail for everyone: an outage, not one client's doing."""
    row = db.execute(
        f"SELECT COUNT(*) n, COUNT(DISTINCT ip) clients, AVG(outcome IN ({','.join('?' * len(ev.LOGIN_FAILED))})) failed"
        f" FROM events WHERE is_auth=1 AND period=0 AND ip IS NOT NULL AND ({signal['kind']} IS NOT ?)",
        [*ev.LOGIN_FAILED, signal["value"]]).fetchone()
    return row["n"] >= 20 and row["clients"] >= 5 and row["failed"] >= 0.5


def failures_are_visible(db, signal):
    """The login routes behind most of these successes do refuse other clients.
    Otherwise "all succeeded" may only mean that they answer 200 whatever happens."""
    cond, args = where(signal)
    routes = db.execute(f"SELECT method, route, COUNT(*) n FROM events WHERE {cond} AND outcome=? GROUP BY method, route",
                        [*args, ev.SUCCESS]).fetchall()
    total = sum(r["n"] for r in routes)
    for r in routes:
        if r["n"] < 0.1 * total:
            continue
        calls, refused = db.execute(
            f"SELECT COUNT(*), SUM(outcome=?) FROM events WHERE period=0 AND method=? AND route=? AND {signal['kind']} IS NOT ?",
            (ev.UNAUTHENTICATED, r["method"], r["route"], signal["value"])).fetchone()
        if (refused or 0) < max(2, 0.01 * calls):
            return False
    return bool(routes)


def interpret(db, signal, baseline):
    """(corroborating observations, innocent patterns) for one signal.

    A pattern "explains" the signal when the data shows it, and only "weakens" it
    when it is plausible but cannot be told apart from an attack."""
    seen, patterns = [], []
    name, outcomes = signal["type"], signal["outcomes"]
    failed = share(outcomes, ev.LOGIN_FAILED)

    def note(effect, title, detail):
        patterns.append({"effect": effect, "title": title, "detail": detail})

    def note_logins_work(title, detail):
        if failures_are_visible(db, signal):
            note("explains", title, detail)
        else:
            note("weakens", title, detail + " But this route hardly ever refuses anyone else in these logs, so it may not record failures.")

    if name == "success-after-failures":
        if signal["unclear"]:
            note("weakens", "Unclear answer", "The text that says which of these logins failed may come from the client.")
            return [], patterns
        return ["a login succeeded right after the failures"], patterns
    if name == accounts.NAME:
        return accounts.interpret_change(signal)
    if name in slow.FAST:
        return slow.interpret_slow(db, signal, name == slow.WALK and is_sequential(db, signal),
                                   name != slow.WALK and others_fail_too(db, signal))
    if name == links.EVASION:
        return links.interpret_evasion(signal)
    if name == "known-tool":
        note("weakens", "Authorised test", "A test you ordered looks the same, and anyone can claim this user agent.")
        return [f"the user agent names a known attack tool ({wide.tool_named(signal['value'])})"], patterns

    cond, args = where(signal)
    seen += [f"the user agent names a known attack tool ({tool})" for tool in wide.tools_in(db, cond, args)]
    if signal["kind"] == "app":
        more, patterns = wide.interpret_surge(db, signal, (baseline or {}).get(name), signal["ratio"])
        return seen + more, patterns
    if signal["kind"] == "ip":
        seen += links.observations(db, cond, args, failed >= 0.5)
    if wide.crawler_share(db, cond, args) > 1 - wide.TYPICAL:
        note("weakens", "Declared crawler", "The user agent says it is a crawler. Anyone can claim that; check its "
             "address against the crawler's published ranges.")

    if name in ("credential-stuffing", "distributed-brute-force"):
        if failed >= 0.7:
            seen.append(f"{failed:.0%} of these logins failed")
        if name == "credential-stuffing" and share(outcomes, {ev.SUCCESS}) >= 0.8:
            note_logins_work("Shared address", "Almost every login succeeded, as when an office signs in behind one address.")
        if signal["kind"] == "agent":
            note("weakens", "Shared browser", "Only the user agent links these logins, and many people share one. A login "
                 "outage looks the same.")
        elif others_fail_too(db, signal):
            note("weakens", "Login outage", "Logins also fail for most other clients in the period.")
    elif name == "brute-force":
        tried = db.execute(f"SELECT COUNT(DISTINCT user) FROM events WHERE {cond}", args).fetchone()[0]
        if failed >= 0.5:
            seen.append(f"{failed:.0%} of these logins failed" if signal["is_auth"]
                        else f"the server refused {failed:.0%} of the calls")
        if signal["is_auth"]:
            if share(outcomes, {ev.SUCCESS}) >= 0.8:
                note_logins_work("Working logins", "Almost every one of these calls succeeded.")
            if others_fail_too(db, signal):
                note("weakens", "Login outage", "Logins also fail for most other clients in the period.")
            if tried == 0 and failed >= 0.5:
                note("weakens", "Unknown account", "These logs do not say which account was tried. An app stuck with an "
                     "old password looks the same as a brute force; the application's own logs can tell.")
            if tried == 1 and failed >= 0.5:
                note("weakens", "Outdated credential", "One client on one account: an app or job stuck with an old "
                     "password looks the same.")
        else:
            if failed >= 0.5:
                note("weakens", "Outdated credential", "One client repeating one refused call: an expired token in a "
                     "retry loop looks the same.")
            elif signal["regular"]:
                note("explains", "Fixed interval", f"The call repeats every {signal['interval']:.0f}s, as polling, a "
                     "health check or a job does.")
            if signal["after_error"] >= 0.5:
                note("explains", "Retry after an error", f"{signal['after_error']:.0%} of the calls follow a server error.")
    elif name == "enumeration":
        sequential = is_sequential(db, signal)
        forbidden, missing = share(outcomes, {ev.FORBIDDEN}), share(outcomes, {ev.NOT_FOUND})
        if sequential:
            seen.append("the ids are consecutive")
        if forbidden >= 0.3:
            seen.append(f"access was denied on {forbidden:.0%} of the calls")
        elif missing >= 0.5 and sequential:
            seen.append(f"{missing:.0%} of the ids do not exist")
        elif missing >= 0.5:
            note("weakens", "Broken links", "The ids are missing but not consecutive: a page with dead links looks the same.")
        if share(outcomes, {ev.UNAUTHENTICATED}) >= 0.5:
            note("weakens", "Expired session", "The calls failed for lack of a valid login, not for lack of permission.")
        if failed < 0.05:
            note("weakens", "Bulk read", "Every call was allowed: an export or a sync looks the same. Confirm this "
                 "client is meant to read so many.")
    elif name == "resource-burst":
        if share(outcomes, {ev.NOT_FOUND, ev.FORBIDDEN}) >= 0.5:
            seen.append(f"{share(outcomes, {ev.NOT_FOUND, ev.FORBIDDEN}):.0%} of the routes do not exist or are off limits")
        elif failed < 0.05:
            note("weakens", "Allowed traffic", "Every call was allowed: a load test or a busy client looks the same.")

    if baseline is not None and signal["route"]:
        usual = baseline.get((signal["method"], signal["route"]), 0)
        if usual and signal["count"] >= usual["ratio"] * usual["peak"]:
            seen.append(f"{signal['count'] / usual['peak']:.0f} times the busiest client of the normal period")
        elif usual and signal["count"] <= 1.5 * usual["peak"] and failed < 0.3:
            note("explains", "Usual volume", "The busiest client of the normal period calls this route as often.")
    return seen, patterns


def suspects_in(signals):
    return {(s["kind"], s["value"]) for s in signals if s["type"] in BEHAVIOUR and s["kind"] != "agent"}


def baseline_peaks(db, limits, routes):
    """Busiest window of any one client, per call, in the normal period."""
    peaks = {}
    for kind in ("user", "session", "ip"):
        rows = db.execute(f"SELECT * FROM events WHERE {kind} IS NOT NULL AND route IS NOT NULL AND period=1"
                          f" ORDER BY {kind}, ts, id")
        for _, events in itertools.groupby(rows, key=lambda r: r[kind]):
            windows = {}
            for row in events:
                windows.setdefault((row["method"], row["route"]), Window(limits["window_minutes"] * 60, False)).add(row, None)
            for call, window in windows.items():
                size = max(window.peak["size"], peaks.get(call, {}).get("peak", 0))
                peaks[call] = {"peak": size, "ratio": limits["baseline_ratio"]}
    wide.set_suspects(db, suspects_in(Detector(db, limits, routes, period=1).run()), period=1)
    for name in (wide.LOGINS, wide.ROUTES, wide.SIGNUPS):
        window, _ = wide.surge(db, name, lambda distinct: Window(limits["window_minutes"] * 60, distinct), period=1,
                               min_addresses=1 if name == wide.SIGNUPS else wide.MIN_ADDRESSES)
        peaks[name] = window.peak["size"] if window else 0
    return peaks


def merge_views(signals):
    """One client seen as an address, a session and a user gives the same signal
    up to three times: keep the strongest identity and list the others."""
    order = {"user": 0, "session": 1, "ip": 2, "agent": 3}
    kept = {}
    for s in sorted(signals, key=lambda s: (order[s["kind"]], -s["size"])):
        key = (s["type"], s["method"], s["route"], s["resource"], s["from"], s["to"], s["count"])
        if s["type"] != "success-after-failures" and key in kept:
            kept[key]["also"].append((s["kind"], s["value"]))
        else:
            kept[key if key not in kept else (*key, s["kind"], s["value"])] = {**s, "also": []}
    return list(kept.values())


# --- coverage ---------------------------------------------------------------

def coverage_notes(db, files, normaliser, start, end):
    """Plain statements about what the data cannot show; any of them rules out
    "likely legitimate"."""
    notes = []
    for f in files:
        name = f"File {f['file']}"
        if f["unread"] > 0.01 * max(f["records"], 1):
            notes.append(f"{name}: {f['unread']} of {f['records']} records had no readable event or timestamp.")
        notes += [f"{name}: {gap}" for gap in f["gaps"]]
        if f["partial"]:
            notes.append(f"{name}: the source marked the result as partial.")
        read = f["records"] - f["unread"]
        if not f["pages"] and read >= 100 and (read % 1000 == 0 or read in (100, 500)):
            notes.append(f"{name}: exactly {read} records, which looks like a query limit rather than the whole period.")
        if start and f["first"] and f["first"] - start > 900:
            notes.append(f"{name}: starts at {iso(f['first'])}, after the requested period begins.")
        if end and f["last"] and end - f["last"] > 900:
            notes.append(f"{name}: ends at {iso(f['last'])}, before the requested period does.")
    pages, more = sum(f["pages"] for f in files), sum(f["more"] for f in files)
    if pages and more >= pages:
        notes.append("The last page of the Datadog export says more results follow.")
    total, with_client = db.execute(
        "SELECT COUNT(*), SUM(COALESCE(user,session,ip,agent) IS NOT NULL) FROM events WHERE period=0").fetchone()
    if total and (with_client or 0) < 0.8 * total:
        notes.append(f"{1 - (with_client or 0) / total:.0%} of the events name no client.")
    if only_proxy(db):
        notes.append("Every address is internal: the logs hold the proxy's address, not the client's.")
    times = db.execute("SELECT MIN(ts), MAX(ts) FROM events WHERE period=0").fetchone()
    if total and times[1] > times[0]:
        usual = (times[1] - times[0]) / total
        gap = db.execute("SELECT MAX(g), t FROM (SELECT ts - LAG(ts) OVER (ORDER BY ts) g, ts t FROM events WHERE period=0)").fetchone()
        if gap[0] and gap[0] > max(900, 100 * usual):
            notes.append(f"No events for {gap[0] / 60:.0f} minutes before {iso(gap[1])}.")
    return notes


def remarks(files):
    """Worth knowing, but no gap in the data."""
    said = [f"File {f['file']}: {text}" for f in files for text in f["remarks"]]
    return said + [f"File {f['file']}: its times have no time zone and were read as UTC. Say which one with --timezone."
                   for f in files if f["no_zone"]]


def only_proxy(db):
    """Nearly every call comes from one internal address."""
    rows = db.execute("SELECT ip, COUNT(*) n FROM events WHERE period=0 AND ip IS NOT NULL GROUP BY ip ORDER BY n DESC").fetchall()
    return bool(rows) and not is_public(rows[0]["ip"]) and rows[0]["n"] >= 0.95 * sum(r["n"] for r in rows)


def is_public(address):
    found = ev.parse_ip(address.split("/")[0])
    return bool(found and found[1])


def iso(ts):
    return datetime.datetime.fromtimestamp(ts, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


# --- findings ---------------------------------------------------------------

WORDS = re.compile(r"([^\w]|_)")


class Pseudonyms:
    """Stable names for clients, given out only to those the report mentions."""

    def __init__(self):
        self.names, self.counts, self.sizes = {}, collections.Counter(), None

    def of(self, kind, value):
        if value is None:
            return None
        if kind == "app":
            return "all clients"
        if (kind, value) not in self.names:
            self.counts[kind] += 1
            self.names[(kind, value)] = f"{kind}-{self.counts[kind]:02d}"
        return self.names[(kind, value)]

    def mask(self, text, db, limit=120):
        """Log text without the clients it may name, then without secrets and
        cut: a user can be part of a route, an action or a user agent."""
        if not text:
            return text
        if self.sizes is None:                    # how many parts the names have
            self.sizes = sorted({len(WORDS.split(r[0])) for r in db.execute(
                "SELECT DISTINCT user FROM events WHERE user IS NOT NULL")}, reverse=True)
        if len(text) > 500:                       # far beyond what is shown; drop a name cut in half
            text = re.sub(r"\S*\Z", "", text[:500]) or "[cut]"

        lookups = 0

        def is_user(word):
            return len(word) >= 2 and not (word.isdigit() and len(word) < 4) and db.execute(
                "SELECT 1 FROM events WHERE user=? LIMIT 1", (word.lower(),)).fetchone()

        def hide(match):
            nonlocal lookups
            parts = WORDS.split(match.group())
            for size in self.sizes:
                lookups += max(0, len(parts) - size + 1)
                if lookups > MAX_LOOKUPS:         # made to be slow: show nothing of it
                    return "[cut]"
                for i in range(len(parts) - size + 1):
                    if is_user("".join(parts[i:i + size])):
                        parts[i:i + size] = ["[user]"]
            return "".join(parts)

        for (kind, value), name in self.names.items():
            if kind != "agent" and len(value) >= 4:   # an agent is shown as text
                text = re.sub(r"(?<!\w)" + re.escape(value) + r"(?!\w)", lambda _: name, text, flags=re.I)
        if text.startswith("/"):
            text = "/".join("{id}" if is_user(p) else p for p in text.split("/"))
        return ev.redact(re.sub(r"[^\s/;,()]+", hide, text), limit)

    def table(self):
        return {name: value for (_, value), name in self.names.items()}


def cite(db, signal, names):
    """A few events that show the signal: its start, its end and any login."""
    if signal["type"] == "success-after-failures":
        ids = signal["logins"][:CITED]
        rows = db.execute(f"SELECT * FROM events WHERE id IN ({','.join('?' * len(ids))}) ORDER BY ts", ids).fetchall()
    else:
        cond, args = where(signal)
        half = CITED // 2
        rows = db.execute(f"SELECT * FROM events WHERE {cond} ORDER BY ts, id LIMIT {half}", args).fetchall()
        last = db.execute(f"SELECT * FROM events WHERE {cond} ORDER BY ts DESC, id DESC LIMIT {half}", args).fetchall()
        rows += [r for r in reversed(last) if r["id"] not in {x["id"] for x in rows}]
    return [{"ref": f"F{r['file']}:L{r['line']}", "time": iso(r["ts"]), "source": r["source"], "method": r["method"],
             "route": r["route"], "status": r["status"], "outcome": r["outcome"],
             "clients": [names.of(k, r[k]) for k in ("ip", "user", "session") if r[k]],
             "agent": r["agent"]} for r in rows]


def measured(signal):
    span = max(1, round(signal["to"] - signal["from"]))
    lasted = f"{span}s" if span < 120 else f"{span / 60:.0f} min" if span < 7200 else f"{span / 3600:.0f} hours"
    unit = {"brute-force": "calls", "enumeration": "different resources", "credential-stuffing": "accounts",
            "distributed-brute-force": "addresses", "resource-burst": "routes",
            "success-after-failures": "failures, then a login", wide.LOGINS: "failed logins",
            wide.ROUTES: "routes that do not exist", "known-tool": "calls",
            slow.STUFFING: "accounts", slow.DISTRIBUTED: "addresses", slow.WALK: "different resources",
            wide.SIGNUPS: "sign-ups", links.EVASION: "addresses that took over",
            accounts.NAME: "routes new for this account"}[signal["type"]]
    return f"{signal['size']} {unit} in {lasted}" + (f" from {signal['distinct']} addresses" if signal["kind"] == "app" else "")


def judge(case, capped):
    """(verdict, confidence, reason) for one client. Several volume signals over
    the same calls count once; what the server answered, the order of the ids and
    a login that worked are different observations."""
    signals = case["signals"]
    volume = [s for s in signals if s["type"] in BEHAVIOUR]
    seen = {text for s in signals for text in s["seen"]}
    explained = [s for s in volume if any(p["effect"] == "explains" for p in s["patterns"])]
    weakened = [s for s in volume if s["patterns"]]
    entered = any(s["type"] == "success-after-failures" and not s["unclear"] for s in signals)
    clear = [s for s in volume if s["seen"] and not s["patterns"]]
    if clear or (entered and any(s["seen"] for s in volume if s not in explained)):
        moved = any(s["type"] == links.EVASION for s in signals)
        strength = "low" if capped else "high" if entered or moved or len({t for s in clear for t in s["seen"]}) > 1 else "medium"
        return ATTACK, strength, "Unusual volume and " + "; ".join(sorted(seen)) + "."
    if volume and len(explained) == len(volume) == len(signals):
        return LEGITIMATE, "medium", explained[0]["patterns"][0]["detail"]
    if entered and not volume:
        return INCONCLUSIVE, "low", "A login worked after several failures. The account's owner can say if it was them."
    if not volume:
        only = signals[0]
        return INCONCLUSIVE, "low", f"{LABELS[only['type']]}. {only['patterns'][0]['detail']}"
    if weakened:
        open_ones = [s for s in signals if s["patterns"] and s not in explained]   # what still needs an answer
        detail = (open_ones or weakened)[0]["patterns"][0]
        return INCONCLUSIVE, "low", f"{detail['title']} is a possible explanation. {detail['detail']}"
    return INCONCLUSIVE, "low", "Unusual volume alone does not tell an attack from a busy client."


def build(db, args, normaliser, files, limits, routes, baseline, databases):
    names = Pseudonyms()
    signals = Detector(db, limits, routes).run()
    signals = merge_views(signals + slow.find_slow(db, limits, slow.make_factory(Window), signals))
    wide.set_suspects(db, suspects_in(signals))
    signals += wide.find_surges(db, limits, lambda distinct: Window(limits["window_minutes"] * 60, distinct))
    signals += wide.find_tools(db, collections.Counter)
    signals += links.find_evasion(db, limits["limit_evasion"], collections.Counter)
    if baseline is not None:
        signals += accounts.find_changes(db, limits["account_new_routes"], collections.Counter)
    for s in signals:
        s["ratio"] = limits["baseline_ratio"]
        s["seen"], s["patterns"] = interpret(db, s, baseline)
        s["hints"] = []
        if s["type"] in BEHAVIOUR and s["kind"] != "agent":
            pace = wide.agent_pace(db, *(where(s) if s["kind"] == "app" else (f"{s['kind']}=? AND period=0", [s["value"]])))
            s["hints"] = [pace] if pace else []
    notes = coverage_notes(db, files, normaliser, args.start, args.end)

    cases = collections.OrderedDict()
    for s in signals:
        cases.setdefault((s["kind"], s["value"]), []).append(s)
    ranked = []
    for (kind, value), group in cases.items():
        capped = kind == "agent" or (kind == "ip" and not is_public(value))
        verdict, confidence, reason = judge({"signals": group}, capped)
        if verdict == LEGITIMATE and notes:
            verdict, confidence = INCONCLUSIVE, "low"
            reason += " The data has gaps, so this is not enough to rule an attack out."
        background = verdict == ATTACK and links.found_nothing(db, {"kind": kind, "value": value, "signals": group})
        if background:
            reason = "Automated scan that found nothing: what it asked for does not exist here."
        ranked.append({"background": background, "kind": kind, "value": value, "signals": group, "verdict": verdict,
                       "confidence": confidence, "reason": reason, "capped": capped})
    order = [ATTACK, INCONCLUSIVE, LEGITIMATE]
    ranked.sort(key=lambda c: (order.index(c["verdict"]), c["background"], ["high", "medium", "low"].index(c["confidence"]),
                               -max(s["size"] for s in c["signals"])))

    evidence, clients, check_first, total, listed, sweeps = [], [], [], 0, set(), 0
    for case in ranked:
        name = names.of(case["kind"], case["value"])
        refs = []
        sweeps += case["background"]
        for s in case["signals"]:
            total += 1
            if case["background"] and sweeps > MAX_SWEEPS:
                continue
            if len(evidence) >= MAX_SIGNALS and s["type"] != "success-after-failures":
                continue
            ref = f"E{len(evidence) + 1}"
            refs.append(ref)
            cited = cite(db, s, names)
            evidence.append({
                "id": ref, "signal": s["type"], "label": LABELS[s["type"]], "client": name,
                "also": [names.of(k, v) for k, v in s["also"]], "method": s["method"], "route": s["route"],
                "measured": measured(s), "limit": s["limit"], "total": s["total"], "from": iso(s["from"]), "to": iso(s["to"]),
                "answers": {k: v for k, v in sorted(s["outcomes"].items(), key=lambda kv: -kv[1])},
                "observations": s["seen"], "patterns": s["patterns"], "hints": s["hints"], "events": cited})
            if s["type"] == "success-after-failures" and not listed.issuperset(s["logins"]):
                listed.update(s["logins"])
                entered = [names.of("user", r[0]) for r in db.execute(
                    f"SELECT DISTINCT user FROM events WHERE id IN ({','.join('?' * min(len(s['logins']), 500))})"
                    " AND user IS NOT NULL", s["logins"][:500])]
                check_first.append({"evidence": ref, "accounts": entered or [name], "client": name})
        clients.append({"client": name, "background": case["background"], "verdict": case["verdict"], "confidence": case["confidence"],
                        "reason": case["reason"], "evidence": refs,
                        "capped": "The client is known only by a user agent or an internal address." if case["capped"] else None})

    suspects = [c for c in ranked if not c["background"] and c["kind"] in ("user", "session", "ip") and (
        c["verdict"] == ATTACK or any(s["type"] == links.EVASION for s in c["signals"]))]
    signups = [{"client": names.of("ip", r["ip"]) or names.of("user", r["user"]) or names.of("session", r["session"]),
                "time": iso(r["ts"]), "route": r["route"]} for r in links.registrations(db, suspects)]

    entered = [c for c in ranked if c not in suspects and any(s["type"] == "success-after-failures" for s in c["signals"])]
    stories, followed = story.tell(db, suspects + entered, names, iso)

    def locate(address):
        return origins.place(address, databases, normaliser.places.get(address))

    for client, case in zip(clients, ranked):
        client["country"] = locate(case["value"])["country"] if case["kind"] == "ip" else None
    sources = origins.collect(db, [c for c in ranked if not c["background"] and c["verdict"] != LEGITIMATE],
                              names, followed, where, locate, iso)

    for e in evidence:                            # last, when every client has its name
        e["route"] = names.mask(e["route"], db)
        for event in e["events"]:
            event["route"], event["agent"] = names.mask(event["route"], db), names.mask(event["agent"], db)

    for r in signups + [step for told in stories for step in told["steps"]]:
        r["route"] = names.mask(r["route"], db)

    top = ranked[0] if ranked else None
    span = db.execute("SELECT MIN(ts), MAX(ts), COUNT(*) FROM events WHERE period=0").fetchone()
    return {
        "version": 1, "title": args.title, "created": iso(datetime.datetime.now().timestamp()),
        "verdict": top["verdict"] if top else INCONCLUSIVE,
        "confidence": top["confidence"] if top else "low",
        "reason": top["reason"] if top else "No signal found in the period. That does not prove there was no attack: "
                                            "a slow one stays below every limit.",
        "period": {"from": iso(span[0]), "to": iso(span[1]), "events": span[2]},
        "check_first": check_first, "registrations": signups, "stories": stories, "scans": sweeps, "clients": clients, "evidence": evidence,
        "checks": checks.assess(db, signals, (span[1] - span[0]) / 3600, limits["slow_window_hours"], baseline is not None,
                                only_proxy(db)),
        "omitted": total - len(evidence), "timeline": timeline(db, signals),
        "coverage": {"files": [{**{k: f[k] for k in ("file", "records", "events", "unread", "outside", "merged")},
                                "sources": sorted(f["sources"]), "from": iso(f["first"]) if f["first"] else None,
                                "to": iso(f["last"]) if f["last"] else None} for f in files],
                     "notes": notes, "remarks": remarks(files), "baseline": baseline is not None},
        "identification": [{"identity": k, "field": f, "events": n, "share": round(n / max(span[2], 1), 3)}
                           for (k, f), n in sorted(normaliser.used.items(), key=lambda kv: -kv[1])][:12],
        "forwarded": normaliser.forwarded > 0, "limits": {**limits, "routes": routes},
    }, names, sources


def timeline(db, signals):
    """Events per bucket, and how many of them belong to a reported client."""
    first, last = db.execute("SELECT MIN(ts), MAX(ts) FROM events WHERE period=0").fetchone()
    step = next((s for s in (60, 300, 900, 3600, 21600, 86400) if (last - first) / s <= 120),
                (last - first) / 120)
    db.execute("CREATE TEMP TABLE flagged(kind TEXT, value TEXT, PRIMARY KEY(kind, value))")
    db.executemany("INSERT OR IGNORE INTO flagged VALUES(?,?)", {(s["kind"], s["value"]) for s in signals})
    surges = [wide.calls_of(s["type"]) for s in signals if s["kind"] == "app"]
    conditions = [f"EXISTS(SELECT 1 FROM flagged WHERE kind='{k}' AND value={k})" for k in ev.KINDS] + \
                 [f"COALESCE({cond}, 0)" for cond, _ in surges]
    rows = db.execute(
        f"SELECT CAST((ts-?)/? AS INT) b, COUNT(*), SUM({' OR '.join(conditions)})"
        " FROM events WHERE period=0 GROUP BY b ORDER BY b",
        [first, step, *(value for _, values in surges for value in values)]).fetchall()
    return {"start": iso(first), "step": step, "buckets": [[r[0], r[1], r[2] or 0] for r in rows]}


# --- commands ---------------------------------------------------------------

def read_config(path):
    """The `investigate:` block of .octopus.yml: numbers, and limits per route."""
    limits, routes, inside, in_routes = dict(DEFAULTS), {}, False, False
    try:
        lines = open(path, encoding="utf-8").read().splitlines()
    except OSError:
        return limits, routes
    for line in lines:
        if re.match(r"^\S", line):
            inside, in_routes = line.split("#")[0].strip() == "investigate:", False
            continue
        m = re.match(r"^( {2}| {4})(\"[^\"]+\"|'[^']+'|[^\s:#][^:]*):\s*(\d+)?\s*(#.*)?$", line) if inside else None
        if not m:
            continue
        key, number = m.group(2).strip("\"'"), m.group(3)
        if len(m.group(1)) == 2:
            in_routes = key == "routes"
            if key in limits and number and int(number) > 0:
                limits[key] = int(number)
        elif in_routes and number and int(number) > 0:
            routes[key] = int(number)
    return limits, routes


def write_private(path, data):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=1)


def read_zone(text):
    """A tzinfo from UTC, -03:00 or America/Sao_Paulo."""
    if not text:
        return None
    m = re.fullmatch(r"(?:UTC|GMT)?([+\-])(\d{1,2})(?::?(\d\d))?", text)
    try:
        if m:
            offset = datetime.timedelta(hours=int(m.group(2)), minutes=int(m.group(3) or 0))
            return datetime.timezone(-offset if m.group(1) == "-" else offset)
        return datetime.timezone.utc if text in ("UTC", "GMT", "Z") else zoneinfo.ZoneInfo(text)
    except (ValueError, OSError, KeyError):       # an unknown name is a KeyError
        sys.exit(f"investigate: unknown time zone '{text}' (use UTC, -03:00 or America/Sao_Paulo)")


def cmd_run(args):
    for name in ("start", "end"):
        text = getattr(args, name)
        if text:
            value = ev.parse_time(text)
            if value is None:
                sys.exit(f"investigate: cannot read the time '{text}' (use 2026-01-31T14:00:00Z)")
            setattr(args, name, value)
    mapping = {}
    for item in args.map:
        kind, _, field = item.partition("=")
        if kind not in (*ev.KINDS, "route", "method", "status", "action", "time") or not field:
            sys.exit(f"investigate: --map takes user|session|ip|agent|route|method|status|action|time=<field>, not '{item}'")
        mapping[kind] = field
    limits, routes = read_config(args.config)
    databases = origins.open_databases(args.geo)
    reading = {"mapping": mapping, "zone": read_zone(args.timezone), "date_order": args.date_order, "logins": args.logins}
    normaliser = ev.Normaliser(**reading)
    with tempfile.TemporaryDirectory(prefix="octopus-investigate-") as tmp:      # mode 700
        db = ev.open_store(os.path.join(tmp, "events.db"))
        try:
            files = ev.load(db, args.files, normaliser, tables.read, args.start, args.end)
            if not sum(f["events"] for f in files):
                sys.exit("investigate: no readable event in the period — check --from/--to and the export format")
            peaks = None
            if args.baseline:
                ev.load(db, args.baseline, ev.Normaliser(**reading), tables.read, period=1)
            db.executescript(ev.INDEXES)
            if args.baseline:
                peaks = baseline_peaks(db, limits, routes)
            findings, names, sources = build(db, args, normaliser, files, limits, routes, peaks, databases)
        finally:
            db.close()
    os.makedirs(args.out, mode=0o700)
    write_private(os.path.join(args.out, "findings.json"), findings)
    write_private(os.path.join(args.out, "identities.json"), names.table())
    write_private(os.path.join(args.out, "origins.json"), sources)
    print(f"verdict|{findings['verdict']}|{findings['confidence']}")
    for e in findings["evidence"]:
        print(f"signal|{e['id']}|{e['signal']}|{e['client']}|{e['measured']}")
    for c in findings["check_first"]:
        print(f"check-first|{c['evidence']}|{', '.join(c['accounts'][:10])}")
    for r in findings["registrations"]:
        print(f"registration|{r['client']}|{r['time']}|{r['route']}")
    for s in findings["stories"]:
        print(f"story|{s['client']}|" + (", ".join(f"{n} {result}" for result, n in s["totals"].items()) or "no call"))
    for c in findings["checks"]:
        if c["state"] in (checks.NOT, checks.PARTLY):
            print(f"{c['state'].replace(' ', '-')}|{c['label']}|{c['why']}")
    if findings["scans"]:
        print(f"scans|{findings['scans']}|clients whose scan found nothing")
    for note in findings["coverage"]["notes"]:
        print(f"gap|{note}")
    for note in findings["coverage"]["remarks"]:
        print(f"note|{note}")


def cmd_check(args):
    """Accept hypotheses.json only when every claim cites evidence that exists."""
    with open(os.path.join(args.dir, "findings.json"), encoding="utf-8") as fh:
        findings = json.load(fh)
    with open(os.path.join(args.dir, "identities.json"), encoding="utf-8") as fh:
        real = [v for v in json.load(fh).values() if len(v) >= 5]
    try:
        with open(os.path.join(args.dir, "hypotheses.json"), encoding="utf-8") as fh:
            doc = json.load(fh)
    except FileNotFoundError:
        return
    except ValueError as exc:
        sys.exit(f"investigate: hypotheses.json is not valid JSON: {exc}")
    known, problems = {e["id"] for e in findings["evidence"]}, []
    if not isinstance(doc, dict):
        sys.exit("investigate: hypotheses.json must be an object with `hypotheses` and `next_steps`")
    for key, title, fields in (("hypotheses", "title", ("for", "against")), ("next_steps", "text", ("evidence",))):
        for n, item in enumerate(doc.get(key) or [], 1):
            label = f"{key}[{n}]"
            if not isinstance(item, dict) or not isinstance(item.get(title), str):
                problems.append(f"{label}: needs a `{title}`")
                continue
            cited = [r for f in fields for r in (item.get(f) or [])]
            if key == "hypotheses" and known and not cited:
                problems.append(f"{label}: cites no evidence")
            problems += [f"{label}: unknown evidence '{r}'" for r in cited if r not in known]
    text = json.dumps(doc, ensure_ascii=False).lower()
    if any(value.lower() in text for value in real):
        problems.append("a real identifier appears in the text; use the pseudonym")
    if problems:
        sys.exit("investigate: hypotheses.json rejected\n" + "\n".join(f"  - {p}" for p in problems))


def cmd_reveal(args):
    with open(os.path.join(args.dir, "identities.json"), encoding="utf-8") as fh:
        table = json.load(fh)
    if args.name not in table:
        sys.exit(f"investigate: no '{args.name}' in this investigation")
    # The value came from a log: show control characters instead of sending them.
    print("".join(c if c.isprintable() else c.encode("unicode_escape").decode() for c in table[args.name]))


def main():
    ap = argparse.ArgumentParser(prog="octopus investigate")
    sub = ap.add_subparsers(dest="cmd", required=True)
    run = sub.add_parser("run")
    run.add_argument("files", nargs="+")
    run.add_argument("--from", dest="start")
    run.add_argument("--to", dest="end")
    run.add_argument("--baseline", action="append", default=[])
    run.add_argument("--geo", action="append", default=[])
    run.add_argument("--map", action="append", default=[])
    run.add_argument("--timezone")
    run.add_argument("--date-order", choices=["dmy", "mdy"])
    run.add_argument("--logins", action="store_true")
    run.add_argument("--title", default="Log investigation")
    run.add_argument("--config", default=".octopus.yml")
    run.add_argument("--out", required=True)
    check = sub.add_parser("check")
    check.add_argument("dir")
    reveal = sub.add_parser("reveal")
    reveal.add_argument("dir")
    reveal.add_argument("name")
    args = ap.parse_args()
    if args.cmd == "run":
        for path in args.files + args.baseline:
            if not os.path.isfile(path):
                sys.exit(f"investigate: no such file: {path}")
    {"run": cmd_run, "check": cmd_check, "reveal": cmd_reveal}[args.cmd](args)


if __name__ == "__main__":
    main()
