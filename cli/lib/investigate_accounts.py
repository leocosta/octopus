"""Accounts that stop behaving like themselves: a leaked credential makes few
calls, all of them allowed, so only the account's own history can show it."""

import investigate_events as ev

NAME = "account-change"
MIN_HISTORY = 20             # calls in the normal period needed to know an account
RELEASE = 3                  # more accounts and addresses than this make a route a new feature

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
UNUSUAL = (f"{ELSEWHERE} AND {IS_NEW}"
           " AND NOT EXISTS(SELECT 1 FROM released n WHERE n.method=events.method AND n.route=events.route)")


def find_changes(db, limit, counter):
    """Accounts that used several routes for the first time, from an address they
    had not used either. Needs the normal period (period=1) loaded."""
    db.executescript(HISTORY)
    db.execute(f"INSERT INTO known SELECT user FROM events WHERE period=1 AND {CALLS} GROUP BY user HAVING COUNT(*)>=?",
               (MIN_HISTORY,))
    for table, columns in (("usual_ip", "user, ip"), ("usual_route", "user, method, route"), ("usual_agent", "user, agent")):
        db.execute(f"INSERT OR IGNORE INTO {table} SELECT DISTINCT {columns} FROM events WHERE period=1 AND {CALLS}")

    db.execute(f"CREATE TEMP TABLE released AS SELECT method, route FROM events WHERE period=0 AND {CALLS} AND outcome=?"
               " AND user IN (SELECT user FROM known)"
               f" AND EXISTS(SELECT 1 FROM usual_ip u WHERE u.user=events.user AND u.ip=events.ip) AND {IS_NEW}"
               " GROUP BY method, route HAVING COUNT(DISTINCT user)>? AND COUNT(DISTINCT ip)>?",
               (ev.SUCCESS, RELEASE, RELEASE))
    db.execute("CREATE UNIQUE INDEX temp.by_release ON released(method, route)")

    found = db.execute(f"SELECT user, COUNT(DISTINCT method || ' ' || route) n FROM events WHERE {UNUSUAL}"
                       " GROUP BY user HAVING n>=? ORDER BY n DESC, user", (limit,)).fetchall()
    return [_signal(db, row["user"], row["n"], limit, counter) for row in found]


def _signal(db, user, size, limit, counter):
    cond, args = f"user=? AND {UNUSUAL}", [user]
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
