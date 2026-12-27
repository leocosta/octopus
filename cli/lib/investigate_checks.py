"""Which attacks these logs could have shown: silence means something only where
the calls carry what a check needs."""

import investigate_accounts as accounts
import investigate_events as ev
import investigate_links as links
import investigate_slow as slow
import investigate_wide as wide

FOUND, CLEAR, PARTLY, NOT = "signal found", "no signal", "partly checked", "not checked"
ENOUGH, LITTLE = 0.8, 0.05   # share of the calls that carry a field
NO_LOGIN = "No login call was recognised. The sign-in may use another route name, or one address for every operation."


def assess(db, signals, hours, slow_hours, has_baseline, only_proxy):
    raised = {s["type"] for s in signals}
    guesses = {s["type"] for s in signals if s["is_auth"]}
    every, logins = _shares(db, "1"), _shares(db, "is_auth=1")
    signups = db.execute("SELECT COUNT(*) FROM events WHERE period=0 AND signup=1").fetchone()[0]
    if only_proxy:
        every["address"] = logins["address"] = 0
    checks = []

    def add(name, label, found, shares, needs, missing=None, partly=None):
        absent = [n for n in needs if shares[n] < LITTLE]
        scarce = [f"{n} ({shares[n]:.0%})" for n in needs if LITTLE <= shares[n] < ENOUGH]
        state, why = CLEAR, None
        if found:
            state = FOUND
        elif missing:
            state, why = NOT, missing
        elif absent:
            state, why = NOT, f"The calls do not record: {', '.join(absent)}."
        elif scarce or partly:
            state, why = PARTLY, partly or f"Only some calls record: {', '.join(scarce)}."
        checks.append({"id": name, "label": label, "state": state, "why": why})

    no_login = None if logins["calls"] else NO_LOGIN
    add("repeated-login", "The same login tried again and again",
        raised & {"distributed-brute-force", slow.DISTRIBUTED} or "brute-force" in guesses, logins, ["address"], no_login)
    add("many-accounts", "One origin trying many accounts", raised & {"credential-stuffing", slow.STUFFING}, logins,
        ["address", "account", "answer"], no_login)
    add("many-origins", "Failed logins spread over many addresses", wide.LOGINS in raised, logins, ["address", "answer"], no_login)
    add("entry", "A login that worked after failures", "success-after-failures" in raised, logins, ["client", "answer"], no_login)
    add("walk", "Walking through other people's records", raised & {"enumeration", slow.WALK}, every, ["client", "route"])
    add("scan", "Looking for routes that do not exist", raised & {"resource-burst", wide.ROUTES}, every, ["client", "route", "answer"])
    add("address-change", "Changing address to escape a limit", links.EVASION in raised, every, ["address", "user agent", "route", "answer"])
    add("sign-ups", "Sign-ups in bulk", wide.SIGNUPS in raised, every, ["address", "answer"],
        None if signups else "No sign-up call was recognised. The route may have another name.")
    add("account-change", "A known account behaving unlike itself", accounts.NAME in raised, every, ["account", "address", "route"],
        None if has_baseline else "There is no normal period to compare with (--baseline).")
    add("slow", f"The same, a few calls an hour over {slow_hours} hours", raised & set(slow.FAST), logins, ["address", "account", "answer"], no_login,
        f"The logs cover {hours:.1f} hours." if hours < ENOUGH * slow_hours else None)
    return checks


def _shares(db, cond):
    row = db.execute(
        "SELECT COUNT(*) calls, AVG(ip IS NOT NULL) address, AVG(user IS NOT NULL) account, AVG(agent IS NOT NULL) 'user agent',"
        " AVG(COALESCE(user, session, ip) IS NOT NULL) client, AVG(route IS NOT NULL) route, AVG(outcome<>?) answer"
        f" FROM events WHERE period=0 AND {cond}", (ev.UNKNOWN,)).fetchone()
    return {k: row[k] or 0 for k in row.keys()}
