"""Behaviour that no single client shows: attacks spread over many addresses, the
pace of an AI agent, and the names of known attack tools."""

import re

import investigate_events as ev

EVERYONE = ("app", "all")
LOGINS, ROUTES, SIGNUPS = "login-failure-surge", "missing-route-surge", "registration-surge"
MIN_ADDRESSES = 10
MIN_SAMPLE = 20              # accounts or addresses needed to describe how they behave
TYPICAL = 0.8

# User agents published for attack tools. Easy to change: a match means something,
# the absence of one means nothing.
TOOLS = [(re.compile(r"\bartex\b|artex-enrich|\binfra-hunt/|\bverify-911-probe/", re.I), "ARTEX"),
         (re.compile(r"\bnorma/\d", re.I), "Norma, the agent toolkit under ARTEX and others")]

BURST_GAP, PAUSE = 3, (15, 60)      # seconds
MAX_BURST, MIN_PAUSES = 20, 6


CRAWLER = re.compile(r"bot\b|crawl|spider|slurp", re.I)


def crawler_share(db, cond, args):
    """Share of the calls whose user agent says it is a crawler."""
    total = declared = 0
    for agent, n in db.execute(f"SELECT agent, COUNT(*) FROM events WHERE {cond} GROUP BY agent", args):
        total += n
        declared += n if CRAWLER.search(agent or "") else 0
    return declared / total if total else 0.0


def tool_named(agent):
    return next((name for pattern, name in TOOLS if pattern.search(agent or "")), None)


# --- all clients together ---------------------------------------------------

def set_suspects(db, clients, period=0):
    """Clients already reported on their own are left out of the total."""
    db.execute("CREATE TEMP TABLE IF NOT EXISTS suspects(period INT, kind TEXT, value TEXT, PRIMARY KEY(period, kind, value))")
    db.executemany("INSERT OR IGNORE INTO suspects VALUES(?,?,?)", [(period, *c) for c in clients])


def calls_of(name, period=0):
    """SQL condition and values for the calls a surge is made of."""
    if name == SIGNUPS:
        return "signup=1 AND ip IS NOT NULL AND period=? AND outcome=?", [period, ev.SUCCESS]
    outcomes = sorted(ev.LOGIN_FAILED) if name == LOGINS else [ev.NOT_FOUND, ev.FORBIDDEN]
    cond = f"is_auth=? AND route IS NOT NULL AND ip IS NOT NULL AND period=? AND outcome IN ({','.join('?' * len(outcomes))})"
    cond += "".join(f" AND NOT EXISTS(SELECT 1 FROM suspects WHERE period={int(period)} AND kind='{k}' AND value=events.{k})"
                    for k in ("user", "session", "ip"))
    return cond, [int(name == LOGINS), period, *outcomes]


def surge(db, name, make_window, period=0, min_addresses=MIN_ADDRESSES):
    """(busiest window, its addresses): failed logins, or distinct routes that do
    not exist. No window when too few addresses take part."""
    cond, args = calls_of(name, period)
    window = make_window(name == ROUTES)
    for row in db.execute(f"SELECT * FROM events WHERE {cond} ORDER BY ts, id", args):
        window.add(row, row["route"])
    if not window.peak:
        return None, 0
    addresses = db.execute(f"SELECT COUNT(DISTINCT ip) FROM events WHERE {cond} AND ts BETWEEN ? AND ?",
                           [*args, window.peak["from"], window.peak["to"]]).fetchone()[0]
    return (window, addresses) if addresses >= min_addresses else (None, 0)


def find_surges(db, limits, make_window):
    signals = []
    for name, limit in ((LOGINS, limits["app_failed_logins"]), (ROUTES, limits["app_missing_routes"]),
                        (SIGNUPS, limits["app_registrations"])):
        window, addresses = surge(db, name, make_window)
        if not window or window.peak["size"] < limit:
            continue
        peak = window.peak
        signals.append({
            "type": name, "kind": EVERYONE[0], "value": EVERYONE[1], "route": None, "method": None, "resource": None,
            "who": None, "size": peak["size"], "limit": limit, "count": peak["count"], "distinct": addresses,
            "total": window.total, "from": peak["from"], "to": peak["to"], "outcomes": peak["outcomes"],
            "is_auth": int(name == LOGINS), "also": []})
    return signals


def interpret_surge(db, signal, usual, ratio):
    """(observations, innocent patterns) for a surge."""
    seen, patterns = [], []

    def note(effect, title, detail):
        patterns.append({"effect": effect, "title": title, "detail": detail})

    cond, args = calls_of(signal["type"])
    cond, args = f"{cond} AND ts BETWEEN ? AND ?", [*args, signal["from"], signal["to"]]
    {LOGINS: _login_facts, ROUTES: _route_facts, SIGNUPS: _signup_facts}[signal["type"]](db, signal, cond, args, seen, note)
    if usual and signal["type"] == SIGNUPS and signal["size"] >= ratio * usual and seen:
        patterns.clear()                          # above the usual, and not how people arrive
    if usual:
        if signal["size"] >= ratio * usual:
            seen.append(f"{signal['size'] / usual:.0f} times the busiest moment of the normal period")
        elif signal["size"] <= 1.5 * usual:
            note("explains", "Usual volume", "The normal period has as many.")
    return seen, patterns


def _login_facts(db, signal, cond, args, seen, note):
    # Someone locked out of their own account tries again from the same place.
    accounts = db.execute(
        "SELECT COUNT(*) n, COUNT(DISTINCT ip) places, SUM(outcome=?) entered FROM events WHERE is_auth=1 AND period=0"
        f" AND user IN (SELECT user FROM events WHERE {cond} AND user IS NOT NULL) GROUP BY user",
        [ev.SUCCESS, *args]).fetchall()
    unlike_people = sum(a["n"] == a["places"] and not a["entered"] for a in accounts)
    if len(accounts) >= MIN_SAMPLE and unlike_people >= TYPICAL * len(accounts):
        seen.append(f"{unlike_people / len(accounts):.0%} of the accounts never tried again from the same address, "
                    "as a person would")
    others = db.execute(
        "SELECT COUNT(DISTINCT ip) FROM events WHERE is_auth=1 AND period=0 AND outcome=? AND method<>'GET' AND ts BETWEEN ? AND ?"
        f" AND ip NOT IN (SELECT ip FROM events WHERE {cond})",
        [ev.SUCCESS, signal["from"], signal["to"], *args]).fetchone()[0]
    if others < 5:
        note("weakens", "Login outage", "Hardly anyone else signed in during those minutes, so a login outage looks the same.")


def _signup_facts(db, signal, cond, args, seen, note):
    only = db.execute(
        "SELECT AVG(alone) FROM (SELECT MIN(signup) alone FROM events WHERE period=0 AND method<>'OPTIONS'"
        f" AND ip IN (SELECT ip FROM events WHERE {cond}) GROUP BY ip)", args).fetchone()[0]
    if only >= TYPICAL:
        seen.append(f"{only:.0%} of these addresses signed up and did nothing else")
    note("weakens", "Campaign", "A launch or an invitation to many people looks the same. Compare with a normal period.")


def _route_facts(db, signal, cond, args, seen, note):
    worked = db.execute(
        "SELECT COUNT(DISTINCT method || route) FROM events e WHERE outcome=? AND EXISTS"
        f" (SELECT 1 FROM (SELECT DISTINCT method m, route r FROM events WHERE {cond}) WHERE m=e.method AND r=e.route)",
        [ev.SUCCESS, *args]).fetchone()[0]
    visitors, browsing = db.execute(
        "SELECT COUNT(*), SUM(ok) FROM (SELECT MAX(outcome=?) ok FROM events WHERE period=0"
        f" AND ip IN (SELECT ip FROM events WHERE {cond}) GROUP BY ip)", [ev.SUCCESS, *args]).fetchone()
    if worked > (1 - TYPICAL) * signal["size"]:
        note("weakens", "Broken release", "Many of these routes also answered normally, as when a release removes them.")
    if browsing > (1 - TYPICAL) * visitors:
        note("weakens", "Dead links", "Many of these addresses also load pages that work, as visitors following old links do.")
    if crawler_share(db, cond, args) > 1 - TYPICAL:
        note("weakens", "Declared crawler", "Many of these calls say they come from a crawler. Anyone can claim that.")
    if visitors >= MIN_ADDRESSES and browsing <= (1 - TYPICAL) * visitors and worked <= (1 - TYPICAL) * signal["size"]:
        seen.append("the routes do not exist and most addresses asked for nothing that does")


# --- known tools and the pace of an agent -----------------------------------

def find_tools(db, counter):
    """One signal per user agent that names a known attack tool."""
    signals = []
    for agent, total, first, last in db.execute(
            "SELECT agent, COUNT(*), MIN(ts), MAX(ts) FROM events WHERE period=0 AND agent IS NOT NULL GROUP BY agent").fetchall():
        if not tool_named(agent) or len(signals) >= 10:
            continue
        outcomes = counter({r[0]: r[1] for r in db.execute(
            "SELECT outcome, COUNT(*) FROM events WHERE period=0 AND agent=? GROUP BY outcome", (agent,))})
        signals.append({
            "type": "known-tool", "kind": "agent", "value": agent, "route": None, "method": None, "resource": None,
            "who": None, "size": total, "limit": 1, "count": total, "distinct": 0, "total": total, "from": first,
            "to": last, "outcomes": outcomes, "is_auth": 0, "also": []})
    return signals


def tools_in(db, cond, args):
    found = {tool_named(r[0]) for r in db.execute(
        f"SELECT DISTINCT agent FROM events WHERE {cond} AND agent IS NOT NULL LIMIT 1000", args)}
    return sorted(found - {None})


def agent_pace(db, cond, args):
    """Short bursts of varying size with steady pauses: a program that stops to
    decide its next step. A dashboard repeats the same burst; a person's pauses vary."""
    times = [r[0] for r in db.execute(f"SELECT ts FROM events WHERE {cond} ORDER BY ts LIMIT 5000", args)]
    sizes, pauses, size = [], [], 1
    for before, after in zip(times, times[1:]):
        gap = after - before
        if gap <= BURST_GAP:
            size += 1
        elif PAUSE[0] <= gap <= PAUSE[1]:
            sizes.append(size)
            pauses.append(gap)
            size = 1
        else:
            return None
    if len(pauses) < MIN_PAUSES or max(sizes) > MAX_BURST or len(set(sizes)) < 3:
        return None
    mean = sum(pauses) / len(pauses)
    if (sum((p - mean) ** 2 for p in pauses) / len(pauses)) ** 0.5 > 0.2 * mean:
        return None
    return (f"Bursts of {min(sizes)} to {max(sizes)} calls with pauses of about {mean:.0f}s: the pace of an AI agent "
            "deciding its next step. A legitimate agent has it too.")
