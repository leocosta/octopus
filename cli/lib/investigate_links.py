"""What ties origins together, and what tells an attack from the scans that every
public address receives: a client that goes on from other addresses once it is
limited, sign-ups made along the way, and sweeps that found nothing."""

import investigate_events as ev
import investigate_wide as wide

EVASION = "limit-evasion"
TAKEOVER = 900               # seconds after a refusal in which another address may go on
FRESH = 3                    # an address with more calls than this has a life of its own
MAX_SHARED = 500             # a user agent on more addresses than this links nobody
TYPICAL = 0.8
MIN_AGENTS = 10              # user agents of one address before it is worth saying
MIN_INJECTIONS = 3
MAX_LISTED = 20


def find_evasion(db, limit, counter):
    """One signal per user agent whose limited calls were taken over by addresses
    that did little else. Rare user agents only: a common browser links nobody."""
    calls = dict(db.execute("SELECT ip, COUNT(*) FROM events WHERE period=0 AND ip IS NOT NULL GROUP BY ip").fetchall())
    agents = db.execute(
        "SELECT agent FROM events WHERE period=0 AND ip IS NOT NULL AND agent IN (SELECT agent FROM events WHERE period=0"
        " AND outcome=? AND ip IS NOT NULL) GROUP BY agent HAVING COUNT(DISTINCT ip) BETWEEN ? AND ?",
        (ev.LIMITED, limit + 1, MAX_SHARED)).fetchall()
    return [s for (agent,) in agents if (s := _evasion(db, agent, calls, limit, counter))]


def _evasion(db, agent, calls, limit, counter):
    rows = db.execute("SELECT id, ts, ip, method, route, outcome FROM events WHERE period=0 AND agent=? AND ip IS NOT NULL"
                      " AND route IS NOT NULL ORDER BY ts, id", (agent,)).fetchall()
    limited = {r["ip"] for r in rows if r["outcome"] == ev.LIMITED}
    first = max(limited, key=lambda ip: (calls[ip], ip))
    refused, taken = {}, []
    for r in rows:
        call = (r["method"], r["route"])
        since = refused.get(call)
        if r["ip"] != first and calls[r["ip"]] <= FRESH and since is not None and r["ts"] - since <= TAKEOVER:
            taken.append(r)
        if r["outcome"] == ev.LIMITED:
            refused[call] = r["ts"]
    fresh = {r["ip"] for r in taken}
    if len(fresh) < limit or len(fresh | limited) < TYPICAL * len({r["ip"] for r in rows}):
        return None
    ids = [r["id"] for r in taken][:500]
    return {
        "type": EVASION, "kind": "ip", "value": first, "route": None, "method": None, "resource": None, "who": None,
        "size": len(fresh), "limit": limit, "count": len(taken), "distinct": len(fresh), "total": len(taken),
        "from": taken[0]["ts"], "to": taken[-1]["ts"], "outcomes": counter(r["outcome"] for r in taken), "is_auth": 0,
        "also": [], "calls": (f"id IN ({','.join('?' * len(ids))})", ids)}


def interpret_evasion(signal):
    return ([f"{signal['size']} fresh addresses with the same rare user agent went on with calls that had been limited"],
            [{"effect": "weakens", "title": "Shared sender", "detail": "A service that sends from several addresses "
              "retries the same way."}])


def observations(db, cond, args, is_refused):
    """What one address's calls carry, besides their number."""
    agents, injections = db.execute(
        f"SELECT COUNT(DISTINCT agent), SUM(probe='injection') FROM events WHERE {cond}", args).fetchone()
    seen = []
    if is_refused and agents >= MIN_AGENTS:       # an office has as many, but its calls work
        seen.append(f"one address used {agents} different user agents, and most of its calls were refused")
    if (injections or 0) >= MIN_INJECTIONS:
        seen.append(f"{injections} calls carry an injection or path traversal attempt")
    return seen


def found_nothing(db, case):
    """A sweep of routes that are not here, as every public address receives."""
    if case["kind"] not in ("ip", "session") or any(
            s["type"] not in ("resource-burst", "brute-force") or s["is_auth"] for s in case["signals"]):
        return False
    if wide.tools_in(db, f"{case['kind']}=? AND period=0", [case["value"]]):
        return False                              # someone chose that tool
    reached = db.execute(
        f"SELECT COUNT(DISTINCT route) FROM events WHERE {case['kind']}=? AND period=0 AND outcome NOT IN (?,?)"
        " AND NOT (outcome=? AND probe IS 'scan')", (case["value"], ev.NOT_FOUND, ev.UNKNOWN, ev.FORBIDDEN)).fetchone()[0]
    return reached <= 2                           # the front page and a health check


def registrations(db, cases):
    """Sign-ups accepted from reported clients, and from the addresses that took over."""
    found = {}
    for case in cases:
        for signal in case["signals"]:
            wanted = [(f"{case['kind']}=? AND period=0", [case["value"]])]
            if signal["type"] == EVASION:
                wanted.append(signal["calls"])
            for cond, args in wanted:
                for r in db.execute(f"SELECT * FROM events WHERE {cond} AND signup=1 AND outcome=? ORDER BY ts LIMIT ?",
                                    [*args, ev.SUCCESS, MAX_LISTED]):
                    found[r["id"]] = r
    return sorted(found.values(), key=lambda r: r["ts"])[:MAX_LISTED]
