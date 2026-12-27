"""Where the reported calls came from: the real addresses, for the internal report,
with country and network. A place informs; it never changes the verdict."""

import re
import sys

import investigate_events as ev
import investigate_slow as slow
from mmdb import Database

MAX_ADDRESSES = 500
COUNTRY = re.compile(r"[A-Z]{2}|T1")              # T1 is how some proxies mark Tor
NOWHERE = {"XX", "ZZ"}
ONE_OF_MANY, VISITOR = "one of many", "one of many, perhaps a visitor"
DISTRIBUTED = {"distributed-brute-force", slow.DISTRIBUTED}


def open_databases(paths):
    found = []
    for path in paths:
        try:
            found.append(Database(path))
        except (OSError, ValueError, RecursionError) as exc:
            sys.exit(f"investigate: cannot read {path}: {exc}")
    return found


def place(address, databases, logged):
    """{country, network}. A database wins: a client may forge what a log records."""
    seen = dict.fromkeys(("country", "number", "name"))
    for db in databases:
        try:
            _fill(seen, db.get(address.split("/")[0]))
        except (ValueError, RecursionError) as exc:
            sys.exit(f"investigate: cannot read a location database: {exc}")
    for key, value in (logged or {}).items():
        seen[key] = seen[key] or value
    number = re.sub(r"\D", "", str(seen["number"] or ""))[:10]
    network = " ".join(filter(None, [f"AS{number}" if number else "", _plain(seen["name"])]))
    return {"country": country_code(seen["country"]), "network": network or None}


def _fill(seen, record):
    if not isinstance(record, dict):
        return
    nested = next((record[k] for k in ("country", "registered_country") if isinstance(record.get(k), dict)), {})
    for key, value in (("country", nested.get("iso_code") or record.get("country_code")),
                       ("number", record.get("autonomous_system_number") or record.get("asn")),
                       ("name", record.get("autonomous_system_organization") or record.get("as_name"))):
        seen[key] = seen[key] or value


def country_code(value):
    code = str(value or "").strip().upper()
    return code if COUNTRY.fullmatch(code) and code not in NOWHERE else None


def _plain(text):
    return "".join(c for c in str(text or "") if c.isprintable())[:80].strip()


def collect(db, cases, names, followed, where, locate, iso):
    """The addresses behind the reported clients, most suspicious first."""
    parts, alone = {}, {}                         # address → clients it belongs to; → verdict of its own
    for case in cases:
        label = names.of(case["kind"], case["value"])
        for s in case["signals"]:
            cond, args = where(s)
            if s["type"] in DISTRIBUTED:          # not only the busiest minutes
                failed = sorted(ev.LOGIN_FAILED)
                cond, args = (f"period=0 AND user=? AND is_auth=1 AND outcome IN ({','.join('?' * len(failed))})",
                              [s["value"], *failed])
            for (address,) in db.execute(f"SELECT DISTINCT ip FROM events WHERE {cond} AND ip IS NOT NULL", args):
                parts.setdefault(address, {})[label] = True
                if case["kind"] != "app" and s["type"] not in DISTRIBUTED:
                    alone.setdefault(address, case["verdict"])      # cases come ranked
        for address in followed.get(label, ()):
            parts.setdefault(address, {})[label] = True
            alone.setdefault(address, case["verdict"])
    rows = []
    for address, clients in parts.items():
        calls, first, last, worked = db.execute(
            "SELECT COUNT(*), MIN(ts), MAX(ts), SUM(outcome=?) FROM events WHERE period=0 AND ip=?", (ev.SUCCESS, address)).fetchone()
        rows.append({"address": address, "client": names.names.get(("ip", address)), "part_of": list(clients),
                     "reading": alone.get(address) or (VISITOR if worked else ONE_OF_MANY), "calls": calls, "worked": worked or 0,
                     "from": iso(first), "to": iso(last)})
    order = list(dict.fromkeys([*(c["verdict"] for c in cases), ONE_OF_MANY, VISITOR]))
    rows.sort(key=lambda r: (order.index(r["reading"]), -r["calls"], r["address"]))
    return {"addresses": [{**r, **locate(r["address"])} for r in rows[:MAX_ADDRESSES]], "omitted": max(0, len(rows) - MAX_ADDRESSES)}
