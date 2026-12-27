"""What a reported client did: which calls worked, which were refused, and where
the account it entered was used afterwards."""

import investigate_events as ev
import investigate_links as links

MAX_STORIES = 5
MAX_STEPS = 40
MAX_ENTRIES = 500
# Most telling first: these are the last to be cut from a long story.
RESULTS = ["changed", "signed in", "signed up", "read", "refused", "limited", "error", "unclear", "not found"]
WORKED = RESULTS[:4]


def tell(db, cases, names, iso):
    """One story per suspect, and the addresses each one used. `cases` come ranked."""
    db.execute("CREATE TEMP TABLE IF NOT EXISTS followed(id INTEGER PRIMARY KEY)")
    stories, followed = [], {}
    for case in cases[:MAX_STORIES]:
        db.execute("DELETE FROM followed")
        ties, entered = _follow(db, case, names)
        followed[names.of(case["kind"], case["value"])] = [
            r[0] for r in db.execute("SELECT DISTINCT ip FROM events JOIN followed USING(id) WHERE ip IS NOT NULL")]
        steps, omitted, totals = _steps(db, names, iso)
        stories.append({"client": names.of(case["kind"], case["value"]), "ties": ties, "entered": iso(entered) if entered else None,
                        "totals": totals, "steps": steps, "omitted": omitted})
    return stories, followed


def _follow(db, case, names):
    def follow(cond, args):
        return db.execute(f"INSERT OR IGNORE INTO followed SELECT id FROM events WHERE period=0 AND {cond}", args).rowcount

    ties, logins = [], []
    for s in case["signals"]:
        logins += s.get("logins", [])[:MAX_ENTRIES]
        if s["type"] == links.EVASION:
            cond, args = s["calls"]
            for (address,) in db.execute(f"SELECT DISTINCT ip FROM events WHERE {cond}", args).fetchall():
                follow("ip=?", [address])
                ties.append({"client": names.of("ip", address), "how": "went on with a call that had been limited"})
    entries = db.execute(f"SELECT * FROM events WHERE id IN ({','.join('?' * len(logins))}) ORDER BY ts", logins).fetchall()
    if case["kind"] == "user" and any(s["is_auth"] for s in case["signals"]):
        # The account is the target: only the address that got in is followed.
        for r in entries:
            if r["ip"]:
                follow("ip=? AND (user=? OR user IS NULL) AND ts>=?", [r["ip"], r["user"], r["ts"]])
    else:
        follow(f"{case['kind']}=?", [case["value"]])
    done = set()
    for r in entries:
        if not r["user"] or r["user"] in done:
            continue
        done.add(r["user"])
        ties.append({"client": names.of("user", r["user"]), "how": "account entered after a run of failures"})
        # From addresses this account had never used: its owner goes on as usual.
        if follow("user=? AND ts>? AND ip IS NOT NULL AND ip NOT IN (SELECT ip FROM events WHERE user=? AND ts<? AND ip IS NOT NULL)",
                  [r["user"], r["ts"], r["user"], r["ts"]]):
            ties[-1]["how"] += ", then used from an address new to it"
    return ties, entries[0]["ts"] if entries else None


def _steps(db, names, iso):
    result = (f"CASE WHEN outcome='{ev.SUCCESS}' THEN CASE WHEN signup=1 THEN 'signed up'"
              " WHEN is_auth=1 AND method NOT IN ('GET','HEAD') AND is_login(route) THEN 'signed in'"
              " WHEN method IN ('GET','HEAD') THEN 'read' WHEN method IS NULL THEN 'unclear' ELSE 'changed' END"
              f" WHEN outcome IN ('{ev.UNAUTHENTICATED}','{ev.FORBIDDEN}','{ev.CLIENT_ERROR}') THEN 'refused'"
              f" WHEN outcome='{ev.LIMITED}' THEN 'limited' WHEN outcome='{ev.NOT_FOUND}' THEN 'not found'"
              f" WHEN outcome='{ev.SERVER_ERROR}' THEN 'error' ELSE 'unclear' END")
    db.create_function("is_login", 1, lambda route: not ev.NOT_A_LOGIN.search(route or ""), deterministic=True)
    source = "FROM events JOIN followed USING(id) WHERE method IS NOT 'OPTIONS'"
    totals = {r[0]: r[1] for r in db.execute(f"SELECT {result} r, COUNT(*) {source} GROUP BY r")}
    rows = db.execute(
        f"SELECT {result} r, method, route, MIN(ts) first, MAX(ts) last, COUNT(*) n, COUNT(DISTINCT resource) resources"
        f" {source} GROUP BY r, method, route").fetchall()
    missing = [r for r in rows if r["r"] == "not found"]
    rows = sorted((r for r in rows if r["r"] != "not found"), key=lambda r: (RESULTS.index(r["r"]), -r["n"], r["first"]))
    room = MAX_STEPS - bool(missing)
    steps = [{"result": r["r"], "method": r["method"], "route": r["route"], "count": r["n"], "resources": r["resources"],
              "from": iso(r["first"]), "to": iso(r["last"])} for r in rows[:room]]
    if missing:                                   # a scan: one line says it all
        steps.append({"result": "not found", "method": None, "route": None, "count": sum(r["n"] for r in missing),
                      "resources": len(missing), "from": iso(min(r["first"] for r in missing)),
                      "to": iso(max(r["last"] for r in missing))})
    steps.sort(key=lambda s: s["from"])
    return steps, max(0, len(rows) - room), {k: totals[k] for k in RESULTS if k in totals}
