"""Attacks paced to stay under the short window: a few refused calls an hour, all
day long. Over a day almost any client is busy, so only refusals are counted."""

import collections
import itertools

import investigate_events as ev

STUFFING, DISTRIBUTED, WALK = "slow-credential-stuffing", "slow-distributed-brute-force", "slow-enumeration"
FAST = {STUFFING: "credential-stuffing", DISTRIBUTED: "distributed-brute-force", WALK: "enumeration"}
SAME_CLIENT = 0.8            # share of one user agent that makes many addresses one device
WORKING = 0.5                # share of logins that work behind a shared address
WRITES = "method NOT IN ('GET','HEAD','OPTIONS')"


def find_slow(db, limits, make_window, reported):
    """`reported`: the signals already found, so that a fast attack is not told twice."""
    known = {(s["type"], s["kind"], s["value"]) for s in reported}
    seconds = limits["slow_window_hours"] * 3600
    found = []

    def add(name, kind, value, window, limit, route=None, method=None):
        if window.peak["size"] < limit or (FAST[name], kind, value) in known:
            return
        peak = window.peak
        ids = [r[2] for r in window.rows_of_peak][:500]
        found.append({
            "type": name, "kind": kind, "value": value, "route": route, "method": method, "resource": None, "who": None,
            "size": peak["size"], "limit": limit, "count": peak["count"], "distinct": peak["distinct"], "total": window.total,
            "from": peak["from"], "to": peak["to"], "outcomes": peak["outcomes"], "is_auth": int(name != WALK),
            "calls": (f"id IN ({','.join('?' * len(ids))})", ids)})

    for name, who, what, limit in ((STUFFING, "ip", "user", limits["slow_accounts"]),
                                   (DISTRIBUTED, "user", "ip", limits["sources_per_account"])):
        for value, rows in itertools.groupby(_failed_logins(db, who), key=lambda r: r[who]):
            window = make_window(seconds)
            for r in rows:
                window.add(r, r[what])
            if window.peak:
                add(name, who, value, window, limit)
    for kind, only in (("user", ""), ("session", ""), ("ip", " AND user IS NULL AND session IS NULL")):
        rows = db.execute(
            f"SELECT * FROM events WHERE period=0 AND {kind} IS NOT NULL AND resource IS NOT NULL AND route IS NOT NULL"
            f" AND is_auth=0 AND outcome IN (?,?){only} ORDER BY {kind}, method, route, ts, id", (ev.FORBIDDEN, ev.NOT_FOUND))
        for (value, method, route), group in itertools.groupby(rows, key=lambda r: (r[kind], r["method"], r["route"])):
            window = make_window(seconds)
            for r in group:
                window.add(r, r["resource"])
            add(WALK, kind, value, window, limits["distinct"], route, method)
    return found


def _failed_logins(db, order):
    """Refused logins, without the people who got in from that address."""
    rows = db.execute(
        "SELECT * FROM events e WHERE period=0 AND is_auth=1 AND ip IS NOT NULL AND user IS NOT NULL AND outcome IN (?,?)"
        f" AND {WRITES} AND NOT EXISTS(SELECT 1 FROM events o WHERE o.period=0 AND o.user=e.user AND o.ip=e.ip AND o.is_auth=1"
        f" AND o.outcome=? AND o.{WRITES}) ORDER BY {order}, ts, id", (ev.UNAUTHENTICATED, ev.FORBIDDEN, ev.SUCCESS))
    return (r for r in rows if not ev.NOT_A_LOGIN.search(r["route"] or ""))


def interpret_slow(db, signal, sequential, others_fail):
    seen, patterns = [], []

    def note(title, detail):
        patterns.append({"effect": "weakens", "title": title, "detail": detail})

    if signal["type"] == WALK:
        if sequential:
            seen.append("the ids are consecutive, and every one was refused or missing")
        else:
            note("Broken links", "The ids are not consecutive: a page that lists items this person cannot open, or dead "
                 "links, looks the same.")
        return seen, patterns
    cond, args = signal["calls"]
    if signal["type"] == STUFFING:
        worked = db.execute(f"SELECT AVG(outcome=?) FROM events WHERE period=0 AND is_auth=1 AND ip=? AND {WRITES}",
                            (ev.SUCCESS, signal["value"])).fetchone()[0] or 0
        seen.append("none of these accounts ever got in from this address")
        if worked >= WORKING:
            note("Shared address", "Most logins from this address work, as when many people share one.")
    else:
        agents = db.execute(f"SELECT agent, COUNT(*) n FROM events WHERE {cond} GROUP BY agent ORDER BY n DESC", args).fetchall()
        if agents[0]["agent"] is None or agents[0]["n"] >= SAME_CLIENT * sum(r["n"] for r in agents):
            note("Outdated credential", "One device that moves between networks with an old password looks the same.")
        else:
            seen.append(f"{len(agents)} different user agents failed on this account, and none of them got in")
    if others_fail:
        note("Login outage", "Logins also fail for most other clients in the period.")
    return seen, patterns


def make_factory(window_class):
    """Windows over many hours that also remember which calls made their peak."""
    class Recorder(window_class):
        def __init__(self, seconds):
            super().__init__(seconds, True)
            self.kept, self.rows_of_peak = collections.deque(), []

        def add(self, row, value):
            before = self.peak and self.peak["size"]
            super().add(row, value)
            self.kept.append((row["ts"], value, row["id"]))
            while self.kept[0][0] < row["ts"] - self.seconds:
                self.kept.popleft()
            if self.peak["size"] != before:
                self.rows_of_peak = list(itertools.islice(self.kept, 500))
    return Recorder
