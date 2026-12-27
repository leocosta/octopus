"""Accounts that stop behaving like themselves: a leaked credential makes few
calls, all of them allowed, so only the account's own history can show it."""

NAME = "account-change"
MIN_HISTORY = 20             # calls in the normal period needed to know an account
RELEASE = 3                  # other accounts that make a new route a new feature
MAX_REPORTED = 10

HISTORY = """
CREATE TEMP TABLE known(user TEXT PRIMARY KEY);
CREATE TEMP TABLE usual_ip(user TEXT, ip TEXT, PRIMARY KEY(user, ip));
CREATE TEMP TABLE usual_route(user TEXT, method TEXT, route TEXT, PRIMARY KEY(user, method, route));
CREATE TEMP TABLE usual_agent(user TEXT, agent TEXT, PRIMARY KEY(user, agent));
"""
CALLS = "user IS NOT NULL AND ip IS NOT NULL AND route IS NOT NULL AND is_auth=0"
ELSEWHERE = (f"period=0 AND {CALLS} AND user IN (SELECT user FROM known)"
             " AND NOT EXISTS(SELECT 1 FROM usual_ip u WHERE u.user=events.user AND u.ip=events.ip)")
IS_NEW = ("NOT EXISTS(SELECT 1 FROM usual_route r WHERE r.user=events.user AND r.method=events.method"
          " AND r.route=events.route)")


def find_changes(db, limit, counter):
    """Accounts that used several routes for the first time, from an address they
    had not used either. Needs the normal period (period=1) loaded."""
    db.executescript(HISTORY)
    db.execute(f"INSERT INTO known SELECT user FROM events WHERE period=1 AND {CALLS} GROUP BY user HAVING COUNT(*)>=?",
               (MIN_HISTORY,))
    for table, columns in (("usual_ip", "user, ip"), ("usual_route", "user, method, route"), ("usual_agent", "user, agent")):
        db.execute(f"INSERT OR IGNORE INTO {table} SELECT DISTINCT {columns} FROM events WHERE period=1 AND {CALLS}")

    accounts = {}
    for row in db.execute(f"SELECT user, method, route, {IS_NEW} is_new FROM events WHERE {ELSEWHERE}"
                          " GROUP BY user, method, route").fetchall():
        used, new = accounts.setdefault(row["user"], (set(), set()))
        used.add((row["method"], row["route"]))
        if row["is_new"]:
            new.add((row["method"], row["route"]))
    released = _released(db, {call for _, new in accounts.values() for call in new})

    signals = []
    for user, (used, new) in accounts.items():
        new -= released
        # A trip shows usual routes from a new address; look for the opposite.
        if len(new) >= limit and len(new) >= 0.5 * len(used):
            signals.append(_signal(db, user, len(new), limit, counter))
    return sorted(signals, key=lambda s: -s["size"])[:MAX_REPORTED]


def _released(db, calls):
    """Routes that several accounts started to use: a new feature, not an intruder."""
    return {(method, route) for method, route in calls if db.execute(
        f"SELECT COUNT(DISTINCT user) FROM events WHERE period=0 AND method=? AND route=? AND {CALLS} AND {IS_NEW}",
        (method, route)).fetchone()[0] > RELEASE}


def _signal(db, user, size, limit, counter):
    cond, args = f"user=? AND {ELSEWHERE} AND {IS_NEW}", [user]
    rows = db.execute(f"SELECT ts, outcome, agent FROM events WHERE {cond} ORDER BY ts", args).fetchall()
    usual = {r[0] for r in db.execute("SELECT agent FROM usual_agent WHERE user=?", (user,))}
    return {
        "type": NAME, "kind": "user", "value": user, "route": None, "method": None, "resource": None, "who": None,
        "size": size, "limit": limit, "count": len(rows), "distinct": size, "total": len(rows),
        "from": rows[0]["ts"], "to": rows[-1]["ts"], "outcomes": counter(r["outcome"] for r in rows), "is_auth": 0,
        "also": [], "calls": (cond, args),
        "new_agent": not {r["agent"] for r in rows if r["agent"]} <= usual}


def interpret_change(signal):
    seen = ["the account used addresses and routes that it never used in the normal period"
            + (", with a user agent that is new for it" if signal["new_agent"] else "")]
    return seen, [{"effect": "weakens", "title": "New habit", "detail": "Someone starting a new task from a new network "
                   "looks the same. The account's owner can say if it was them."}]
