"""Log exports → common events, for `octopus investigate`.

Reads what Loki, Axiom and Datadog export (or any JSON / logfmt / access-log
lines), finds who made each call and what came of it, and stores one row per
request in a temporary SQLite file. SQLite does the sorting, so an export in any
order works and memory does not grow with the number of lines.

Everything in a log line may have been written by an attacker: values are cut to
a fixed length, never evaluated, and only leave this module through redact().
"""

import datetime
import hashlib
import ipaddress
import json
import re
import sqlite3
import sys
import unicodedata
from urllib.parse import parse_qsl, unquote_plus, urlsplit

MAX_LINE = 1_000_000
MAX_VALUE = 2048             # what is kept of a value
MAX_TEXT = 65536             # what is read of it
MAX_RETRIES = 50
MAX_DEPTH = 6
MERGE_SECONDS = 60          # log lines of one request land within this span
KINDS = ("user", "session", "ip", "agent")

# Field names, most specific first. Compared without case or punctuation against
# the last one to three parts of a path, so `http.request.client_ip`, `clientIp`
# and `client-ip` are all "clientip".
ALIASES = {
    "user": ["userid", "usrid", "customerid", "accountid", "memberid", "actorid", "username",
             "useremail", "usremail", "login", "principal", "sub", "uid", "user", "email",
             "customer", "account", "clientid", "userprincipalname",
             "usuario", "idusuario", "usuarioid", "nomeusuario", "nomedeusuario", "idcliente", "clienteid", "conta", "cuenta"],
    "session": ["sessionid", "session", "sid", "apikey", "accesstoken", "token"],
    "ip": ["cfconnectingip", "trueclientip", "clientip", "networkclientip", "xforwardedfor",
           "forwardedfor", "xrealip", "realip", "remoteip", "remoteaddr", "remoteaddress",
           "sourceip", "srcip", "sourceipaddress", "calleripaddress", "ipaddress", "clientaddress", "userip", "ip",
           "enderecoip", "enderecodeip", "ipcliente", "ipdocliente", "iporigem", "ipdeorigem", "direccionip"],
    "agent": ["useragent", "httpuseragent", "useragentoriginal", "clientua", "ua", "agentedousuario", "agentedeusuario", "navegador"],
    "route": ["requesturi", "requestpath", "urlpath", "httptarget", "path", "uri", "url",
              "httproute", "route", "endpoint", "caminho", "rota", "ruta"],
    "method": ["httpmethod", "requestmethod", "method", "verb", "metodo", "metodohttp"],
    "status": ["httpstatuscode", "statuscode", "httpstatus", "responsestatus", "status", "code",
               "codigohttp", "statushttp", "codigodestatus", "codigoderesposta"],
    "action": ["eventname", "event", "action", "operation", "evtname", "eventtype", "activity",
               "evento", "tipodeevento", "tipoevento", "acao", "operacao", "atividade", "accion"],
    "trace": ["requestid", "xrequestid", "traceid", "correlationid"],
    "time": ["time", "timestamp", "ts", "datetime", "date", "eventtime", "t"],
    "text": ["message", "msg", "line", "log", "body", "mensagem", "descricao", "mensaje", "descripcion"],
    "request": ["request"],
}
# What a proxy or a log platform says about the client's address. Only names that
# cannot be the country of a profile or of a delivery.
PLACES = {
    "country": ["cfipcountry", "xvercelipcountry", "cloudfrontviewercountry", "ipcountry", "clientcountry",
                "geoipcountryisocode", "geoipcountrycode2", "geoipcountrycode", "clientgeocountryisocode",
                "sourcegeocountryisocode", "geocountryisocode"],
    "number": ["clientasn", "geoipasnumber", "clientasnumber", "sourceasnumber", "geoipasn", "asnumber"],
    "name": ["geoipasname", "clientasorganizationname", "sourceasorganizationname", "asorganizationname", "asorganization"],
}
# The other end of the connection, or the platform, not the client.
NOT_THE_CLIENT = re.compile(
    r"(^|\.)(server|host|hostname|upstream|destination|dest|dst|local|node|pod|kubernetes|k8s|"
    r"container|db|database|peer|dd|aws)(\.|_|$)")
FORWARDED = {"xforwardedfor", "forwardedfor"}
PLACEHOLDERS = {"", "-", "null", "none", "nil", "undefined", "anonymous", "unknown", "0", "n/a"}

ACCESS_LOG = re.compile(
    r'^(\S+) \S+ (\S+) \[([^\]]+)\] "([A-Z]+) (\S+)[^"]*" (\d{3}) \S+(?: "[^"]*" "([^"]*)")?')
REQUEST_LINE = re.compile(r"^([A-Z]{3,7}) (\S+)")
PAIR_KEY = re.compile(r"(?<![\w.\-])([A-Za-z_][\w.\-]{0,80})=(?=\S)")
QUOTED = re.compile(r'"[^"\\]*(?:\\.[^"\\]*)*"', re.S)
BARE = re.compile(r"\S+")
EMAIL = re.compile(r"[A-Za-z0-9._%+\-]{1,64}@[A-Za-z0-9.\-]{1,190}\.[A-Za-z]{2,24}")
IPV4 = re.compile(r"(?<![\w.])\d{1,3}(?:\.\d{1,3}){3}(?![\w.])")
AUTH = re.compile(
    r"(?:^|[/_.\-\s:])(log[-_ ]?in|sign[-_ ]?in|logon|auth|authenticat(?:e|ed|ion)|oauth2?|token|"
    r"otp|mfa|2fa|passw(?:or)?d|sessions?|autentica[cç][aã]o|autenticaci[oó]n|senha|contrase[nñ]a)(?:$|[/_.\-\s:?])", re.I)
# Part of signing in, but not a login: its answer says nothing about a password.
NOT_A_LOGIN = re.compile(
    r"(?:^|[/_.\-\s:])(forgot\w*|recover\w*|reset\w*|regist\w*|sign[-_ ]?(?:up|out)|log[-_ ]?out|refresh\w*|revoke\w*|"
    r"esqueci\w*|recupera\w*|redefini\w*|cadastr\w*|registr\w*)"
    r"(?:$|[/_.\-\s:?])", re.I)
SIGN_UP = re.compile(r"(?:^|[/_.\-\s:])(register|registrations?|sign[-_ ]?up|create[-_ ]?account|cadastr(?:o|ar)|registr(?:o|ar))(?:$|[/_.\-\s:?])", re.I)
# Files and panels that automated scans ask every address for, whatever runs there.
SCANNED = re.compile(
    r"/(?:\.(?:env|git|aws|ssh|svn|hg|vscode|DS_Store|htpasswd)|wp-(?:admin|login|content|includes|json|config)|xmlrpc\.php|"
    r"phpmyadmin|phpinfo|cgi-bin|vendor/phpunit|server-status|actuator|HNAP1|boaform)", re.I)
INJECTED = re.compile(
    r"\.\.[/\\]|/etc/passwd|<script\b|\bunion\s{1,5}(?:all\s{1,5})?select\b|\$\{jndi:|\b(?:sleep|benchmark)\(\d|"
    r"['\"]\s{0,5}(?:or|and)\s{1,5}['\"]?\w{1,20}['\"]?\s{0,5}(?:=|like\b)", re.I)
RESULT_KEYS = {"result", "error", "err", "reason", "outcome", "message", "msg", "event", "action"}
FAILED_TEXT = re.compile(r"\b(fail\w*|invalid|denied|unauthori[sz]ed|forbidden|reject\w*|refused|wrong|incorrect|unsuccessful\w*|"
                         r"falh\w*|fallid\w*|inv[aá]lid\w*|negad\w*|denegad\w*|recusad\w*|rejeitad\w*|rechazad\w*|incorret\w*|incorrect\w*|"
                         r"sem sucesso|sin [eé]xito|insucesso|malsucedid\w*|n[aã]o (?:autori[sz]|autentic|permit)\w*)\b", re.I)
OK_TEXT = re.compile(r"\b(success\w*|succeeded|ok|granted|logged in|signed in|sucesso|bem[- ]sucedid\w*|[eé]xito|exitos\w*)\b", re.I)

UUID = re.compile(r"^[0-9a-f]{8}-?[0-9a-f]{4}-?[0-9a-f]{4}-?[0-9a-f]{4}-?[0-9a-f]{12}$", re.I)
OPAQUE_ID = re.compile(r"^(?=.*\d)[A-Za-z0-9_\-.~=]{16,}$|^(?=.*\d)[0-9a-fA-F]{8,}$"
                       r"|^(?=.*[a-z])(?=.*[A-Z])[A-Za-z0-9_\-]{28,}$")
# What follows one of these in a path names someone, unless it is a page of its own.
COLLECTION = re.compile(r"^(users?|accounts?|members?|customers?|profiles?|u|invites?|reset)$", re.I)
PAGES = {"me", "new", "search", "list", "export", "import", "settings", "all", "count", "register", "signup",
         "profile", "orders", "verify", "confirm", "forgot", "reset", "logout", "v1", "v2", "v3"}
ID_PARAM = re.compile(r"(^|_|-)(id|uuid|number|code)$|Id$", re.I)

# Outcomes. "limited" is a 429; auth redirects say nothing about the result.
SUCCESS, UNAUTHENTICATED, FORBIDDEN, NOT_FOUND, LIMITED, CLIENT_ERROR, SERVER_ERROR, UNKNOWN, UNCLEAR = (
    "success", "unauthenticated", "forbidden", "not found", "rate limited", "client error",
    "server error", "unknown", "unclear")
LOGIN_FAILED = {UNAUTHENTICATED, FORBIDDEN, NOT_FOUND, LIMITED, CLIENT_ERROR, UNCLEAR}


# --- redaction --------------------------------------------------------------

def _luhn(digits):
    total = 0
    for i, ch in enumerate(reversed(digits)):
        n = int(ch) * (1 + i % 2)
        total += n - 9 if n > 9 else n
    return total % 10 == 0


CARD = re.compile(r"(?<!\d)\d(?:[ \-]?\d){12,18}(?!\d)")
SECRETS = [
    (re.compile(r"\beyJ[\w\-]{10,}\.[\w\-]{10,}(?:\.[\w\-]*)?"), "[token]"),
    (re.compile(r"\b(?:sk|pk|rk|gh[pousr]|github_pat|xox[abprs]|SG|AKIA|ASIA)[-_.]?[A-Za-z0-9_\-.]{12,}"), "[token]"),
    (re.compile(r"(?i)\b(bearer|basic)\s+[\w\-.=+/]{6,}"), r"\1 [token]"),
    (re.compile(r"(?i)(pass(?:word|wd)?|pwd|secret|token|api[_-]?key|authorization|cookie|session(?:id)?)"
                r"(\"?\s*[=:]\s*\"?)[^\s\"&;,]+"), r"\1\2[secret]"),
    (EMAIL, "[email]"),
    (re.compile(r"(?i)[A-Za-z0-9._+\-]{1,64}%40[A-Za-z0-9.\-]{1,190}"), "[email]"),
    (re.compile(r"(?<!\d)\d{3}\.\d{3}\.\d{3}-\d{2}(?!\d)|(?<!\d)\d{2}\.\d{3}\.\d{3}/\d{4}-\d{2}(?!\d)"), "[national id]"),
    (re.compile(r"(?<!\d)\d{3}-\d{2}-\d{4}(?!\d)"), "[national id]"),
    (re.compile(r"(?<![\w./])\d{1,3}(?:\.\d{1,3}){3}(?![\w.])"), "[ip]"),   # not Chrome/120.0.0.0
    (re.compile(r"(?i)(?<![\w:])(?:[0-9a-f]{1,4}:){3,7}[0-9a-f:]{1,}"), "[ip]"),
    (re.compile(r"(?<![\w])\+?\(?\d{2,3}\)?[ \-]?\(?\d{2,5}\)?[ \-]?\d{3,5}[ \-]\d{4}(?!\d)"), "[phone]"),
    (re.compile(r"(?<!\d)\+?\d{9,}(?!\d)"), "[number]"),
]


def redact(text, limit=120):
    """Text that is safe to show: no card, credential, address or contact, no
    control character, and short."""
    text = "".join(c if c.isprintable() else " " for c in str(text)[:MAX_VALUE])
    text = CARD.sub(lambda m: "[card]" if _luhn(re.sub(r"\D", "", m.group())) else m.group(), text)
    for pattern, label in SECRETS:
        text = pattern.sub(label, text)
    return text if len(text) <= limit else text[: limit - 1] + "…"


# --- values -----------------------------------------------------------------

def parse_time(value, zone=datetime.timezone.utc):
    """Epoch seconds from an ISO, access-log or numeric (s/ms/µs/ns) timestamp. `zone`
    places a time that does not say its own."""
    if isinstance(value, bool) or value is None:
        return None
    text = str(value).strip()
    if re.fullmatch(r"\d{9,19}(\.\d+)?", text):
        number = float(text)
        while number > 1e11:                      # ms, µs or ns
            number /= 1000
        return number
    m = re.fullmatch(r"(\d{4}-\d\d-\d\d)[T ](\d\d:\d\d(?::\d\d)?)(?:[.,](\d+))?\s*(Z|[+\-]\d\d:?\d\d)?", text)
    try:
        if m:
            clock = m.group(2) if m.group(2).count(":") == 2 else m.group(2) + ":00"
            base = datetime.datetime.strptime(f"{m.group(1)} {clock}", "%Y-%m-%d %H:%M:%S")
            own = m.group(4) and datetime.datetime.strptime(m.group(4).replace("Z", "+0000").replace(":", ""), "%z").tzinfo
            base = base.replace(tzinfo=own or zone)
            return base.timestamp() + float("0." + (m.group(3) or "0"))
        return datetime.datetime.strptime(text, "%d/%b/%Y:%H:%M:%S %z").timestamp()
    except ValueError:
        return None


def parse_ip(value, forwarded=False):
    """(address, is_public) or None. IPv6 is cut to its /64: one device rotates
    through the addresses of its network."""
    parts = [p.strip() for p in str(value).split(",")] if forwarded else [str(value).strip()]
    found = None
    for part in reversed(parts):
        if part.count(":") == 1:
            part = part.split(":")[0]
        try:
            ip = ipaddress.ip_address(part.strip("[]"))
        except ValueError:
            continue
        if ip.version == 6:
            if ip.ipv4_mapped:
                ip = ip.ipv4_mapped
            else:
                net = ipaddress.ip_network(f"{ip}/64", strict=False)
                entry = (str(net), ip.is_global)
                found = found or entry
                if ip.is_global:
                    return entry
                continue
        shared = ip in ipaddress.ip_network("100.64.0.0/10")
        public = not (ip.is_private or ip.is_loopback or ip.is_link_local or shared)
        # Documentation ranges count as private in Python but read as clients.
        public = public or any(ip in ipaddress.ip_network(n) for n in
                               ("192.0.2.0/24", "198.51.100.0/24", "203.0.113.0/24"))
        found = found or (str(ip), public)
        if public:
            # The last public hop: our own proxy wrote it. Earlier ones are
            # whatever the client sent.
            return str(ip), True
    return found


def split_route(url):
    """(route template, resource) — `/orders/123?x=1` → (`/orders/{id}`, `123`)."""
    try:
        parts = urlsplit(url[:MAX_VALUE])
    except ValueError:
        return "/[unreadable]", None
    segments, ids = [], []
    before = ""
    for seg in parts.path.split("/"):
        names_someone = (COLLECTION.match(before) and seg and seg.lower() not in PAGES and not AUTH.search(seg)
                         and not COLLECTION.match(seg))
        before = seg
        if names_someone or seg.isdigit() or UUID.match(seg) or OPAQUE_ID.match(seg) or IPV4.fullmatch(seg) or "@" in seg or "%40" in seg or len(seg) > 40:
            segments.append("{id}")
            ids.append(seg)
        else:
            segments.append(seg)
    ids += [v for k, v in parse_qsl(parts.query)[:20] if ID_PARAM.search(k)]
    return redact("/".join(segments) or "/", 500), "/".join(ids)[:MAX_VALUE] or None


def probe_of(url):
    """Whether an address is one that scans ask for, or carries an injection."""
    text = url[:MAX_VALUE]
    for _ in range(2):                            # often encoded twice
        if INJECTED.search(text):
            break
        text = unquote_plus(text)
    return "injection" if INJECTED.search(text) else "scan" if SCANNED.search(text) else None


def pairs_in(text, is_cut=False):
    """The key=value pairs of a line as (start, start of the value, end, key), in
    one pass: a value of any length costs no more than its length. A quote left
    open is an ordinary character in a message, but in a line of pairs it means
    that the line was cut inside the value."""
    at = 0
    while m := PAIR_KEY.search(text, at):
        quoted = QUOTED.match(text, m.end())
        if quoted or not (is_cut and text[m.end()] == '"'):
            at = (quoted or BARE.match(text, m.end())).end()
        else:
            at = len(text)
        yield m.start(), m.end(), at, m.group(1)


def _in_word(text, at):
    """Whether this position falls in the middle of a word."""
    return 0 < at < len(text) and bool(re.match(r"\w\w", text[at - 1:at + 1]))


def own_words(text, client_values=(), is_cut=False):
    """What the application says in a line, without what the client supplied.
    Everything is located on the original text, so that removing one thing
    cannot change how the next is read."""
    hidden = bytearray(len(text))
    for start, value_at, end, key in pairs_in(text, is_cut):
        end = value_at if norm(key) in RESULT_KEYS else end
        hidden[start:end] = b"\1" * (end - start)
    for value in client_values:
        value = str(value or "")
        at, retries = text.find(value) if re.search(r"\w", value) else -1, 0
        while at >= 0:
            end = at + len(value)
            if not (_in_word(text, at) or _in_word(text, end)):   # "fail" is not part of "failed"
                hidden[at:end] = b"\1" * len(value)
            elif retries < MAX_RETRIES:           # the real one may overlap this one
                retries, end = retries + 1, at + 1
            at = text.find(value, end)
    # One space per hidden run: the text is cut later, and what the client sent
    # must not use up that room.
    kept = "".join("\0" if h else c for c, h in zip(text.replace("\0", " "), hidden))
    return re.sub("\0+", " ", kept)


def outcome_of(status, text, is_auth, client_values=()):
    whole, text = own_words(text), own_words(text, client_values)
    if is_auth and (status or 0) < 400 and FAILED_TEXT.search(whole) and not FAILED_TEXT.search(text):
        return UNCLEAR                           # the failure may be the client's own words
    if status:
        if is_auth and status < 400 and FAILED_TEXT.search(text):
            return UNAUTHENTICATED               # "200 OK, login failed"
        if is_auth and 300 <= status < 400:
            return UNKNOWN                       # a login form redirects either way
        if status < 400:
            return SUCCESS
        named = {401: UNAUTHENTICATED, 403: FORBIDDEN, 404: NOT_FOUND, 410: NOT_FOUND, 429: LIMITED}
        return named.get(status, SERVER_ERROR if status >= 500 else CLIENT_ERROR)
    if FAILED_TEXT.search(text):
        return UNAUTHENTICATED if is_auth else UNKNOWN
    return SUCCESS if OK_TEXT.search(text) else UNKNOWN


# --- export envelopes -------------------------------------------------------

def unwrap(obj, notes):
    """Yield (source, timestamp, unique id, fields) for each record of an export.
    `notes` collects what the envelope says about missing data."""
    if isinstance(obj, list):
        for item in obj:
            yield from unwrap(item, notes)
        return
    if not isinstance(obj, dict):
        return
    data = obj.get("data")
    # Loki HTTP API: data.result[].{stream, values: [[ns, line, …], …]}
    if isinstance(data, dict) and isinstance(data.get("result"), list):
        for stream in data["result"]:
            if not isinstance(stream, dict):
                continue
            for entry in stream.get("values") or []:
                if isinstance(entry, list) and len(entry) >= 2:
                    yield "loki", entry[0], None, {**(stream.get("stream") or {}), "line": entry[1]}
        return
    # logcli --output=jsonl
    if "line" in obj and "timestamp" in obj and isinstance(obj.get("labels", {}), dict):
        yield "loki", obj["timestamp"], None, {**obj.get("labels", {}), "line": obj["line"]}
        return
    # Axiom: tables[] (column-oriented) or matches[]
    if isinstance(obj.get("status"), dict) and obj["status"].get("isPartial"):
        notes["partial"] = True
    if isinstance(obj.get("tables"), list) and obj["tables"]:
        for table in obj["tables"]:
            names = [f.get("name", "") for f in table.get("fields") or []]
            for row in zip(*(table.get("columns") or [])):
                fields = {k: v for k, v in zip(names, row) if v is not None}
                yield "axiom", fields.pop("_time", None), fields.pop("_rowId", None), fields
        return
    if isinstance(obj.get("matches"), list):
        for match in obj["matches"]:
            if isinstance(match, dict):
                yield "axiom", match.get("_time"), match.get("_rowId"), match.get("data") or {}
        return
    # Datadog: data[] of {id, attributes: {timestamp, message, attributes: {…}}}
    if isinstance(data, list) and all(isinstance(d, dict) and "attributes" in d for d in data):
        page = (obj.get("meta") or {}).get("page") or {}
        notes["pages"] = notes.get("pages", 0) + 1
        notes["more"] = notes.get("more", 0) + bool(page.get("after") and data)
        for item in data:
            yield from unwrap(item, notes)
        return
    if isinstance(obj.get("attributes"), dict) and obj.get("type") == "log":
        attrs = dict(obj["attributes"])
        custom = attrs.pop("attributes", None) or {}
        attrs.pop("status", None)                # the log level, not an HTTP status
        attrs.pop("host", None)
        yield "datadog", attrs.pop("timestamp", None), obj.get("id"), {**attrs, **custom}
        return
    if "_time" in obj:
        fields = dict(obj)
        yield "axiom", fields.pop("_time"), fields.pop("_rowId", None), fields
        return
    yield "json", None, None, obj


def read_records(fh, notes):
    """Yield (line number, source, timestamp, unique id, fields); fields is None
    for a line that could not be read. One JSON value per line is streamed; a
    document spread over many lines is loaded whole."""
    with fh:
        first = next((ln for ln in fh if ln.strip()), "").strip()
        fh.seek(0)
        if first[:1] in "[{" and not _loads(first)[0]:
            ok, doc = _loads(fh.read())
            if ok:
                for n, rec in enumerate(unwrap(doc, notes), 1):
                    yield (n, *rec)
                return
            fh.seek(0)
        for n, line in enumerate(fh, 1):
            line = line.strip()
            if not line:
                continue
            if len(line) > MAX_LINE and first[:1] not in "[{":
                yield n, "text", None, None, None
                continue
            ok, doc = _loads(line) if line[0] in "[{" else (False, None)
            if ok:
                for rec in unwrap(doc, notes):
                    yield (n, *rec)
            else:
                fields = parse_text(line)
                yield n, "text", None, None, fields if len(fields) > 1 else None


def _loads(text):
    try:
        return True, json.loads(text)
    except (ValueError, RecursionError):
        return False, None


def parse_text(line):
    """Fields of an access-log or logfmt line; always keeps the text itself."""
    m = ACCESS_LOG.match(line)
    if m:
        ip, user, when, method, url, status, agent = m.groups()
        return {"message": "", "client_ip": ip, "user": user, "time": when, "method": method,
                "url": url, "status": status, "user_agent": agent or ""}
    pairs = [(key, line[at:end]) for _, at, end, key in pairs_in(line, is_cut=True)]
    fields = {}
    for k, v in pairs if len(pairs) > 1 else []:  # the first wins: later ones may come from a value
        fields.setdefault(k, v[1:].removesuffix('"') if v[:1] == '"' else v)
    # The whole line would pass a user agent off as the application's words.
    fields.setdefault("message", own_words(line, is_cut=True).strip() if fields else line[:MAX_TEXT])
    return fields


def _clean(text):
    """Half of a surrogate pair is valid JSON but cannot be stored or hashed."""
    return text.encode("utf-8", "replace").decode("utf-8")


def flatten(obj, prefix="", out=None, depth=0):
    out = {} if out is None else out
    for key, value in obj.items():
        path = _clean(f"{prefix}{key}"[:200])
        if isinstance(value, dict) and depth < MAX_DEPTH:
            flatten(value, path + ".", out, depth + 1)
        elif norm(str(key)) in FORWARDED and isinstance(value, (str, list)):
            # Only the end counts, and a client can make the start any length.
            text = ",".join(str(v) for v in value[-10:]) if isinstance(value, list) else value
            out[path] = _clean(text[-MAX_VALUE:])
        elif isinstance(value, list):
            if value and isinstance(value[0], (str, int, float)):
                out[path] = _clean(",".join(str(v) for v in value[:10])[:MAX_TEXT])
        elif value is not None and not isinstance(value, dict):
            out[path] = value if isinstance(value, (int, float)) else _clean(str(value)[:MAX_TEXT])
    return out


# --- one record → one event -------------------------------------------------

def norm(name):
    if not name.isascii():                        # `Usuário` is `usuario`
        name = unicodedata.normalize("NFKD", name)
    return re.sub(r"[^a-z0-9]", "", name.lower())


class Normaliser:
    """Turns records into events and counts which field provided what."""

    def __init__(self, mapping=None, zone=None, date_order=None, logins=False):
        self.mapping = {kind: norm(field) for kind, field in (mapping or {}).items()}
        self.zone, self.date_order, self.logins = zone, date_order, logins
        self.used = {}                            # (kind, field) → events
        self.forwarded = 0
        self.places = {}                          # address → what the log says of it

    def _index(self, fields):
        index = {}
        for path in fields:
            parts = path.split(".")
            for n in (3, 2, 1):
                if n <= len(parts):
                    index.setdefault(norm("".join(parts[-n:])), path)
            index.setdefault(norm(path), path)
        return index

    def _find(self, kind, fields, index):
        names = [self.mapping[kind]] if kind in self.mapping else ALIASES[kind]
        for name in names:
            path = index.get(name)
            if path is None or str(fields[path]).strip().lower() in PLACEHOLDERS:
                continue
            if kind in ("ip", "user") and kind not in self.mapping and NOT_THE_CLIENT.search(path.lower()):
                continue
            if kind == "status":
                value = str(fields[path]).strip()
                if not re.fullmatch(r"[1-5]\d\d", value):
                    continue                      # a log level or an app code
            if kind == "ip":
                ip = parse_ip(fields[path], forwarded=True)
                if not ip:
                    continue
                self.forwarded += name in FORWARDED
                return path, ip
            return path, fields[path]
        return None, None

    def event(self, when, raw):
        """The event dict, or None when the record has no usable timestamp."""
        fields, spare = flatten(raw), {}
        index = self._index(fields)
        _, text = self._find("text", fields, index)
        text = str(text or "")
        if text[:1] == "{":
            ok, inner = _loads(text)
            if ok and isinstance(inner, dict):
                inner = flatten(inner)
                if any(self._find(k, fields, index)[0] for k in ("user", "ip", "route", "status")):
                    spare, inner = inner, {}      # a payload logged beside the request
                fields.update(inner)
                index = self._index(fields)
                _, text = self._find("text", {**fields}, index)
                text = str(text or "")
                text = "" if text[:1] == "{" else text
        elif text:
            # Pairs found in free text only fill in what the record lacks:
            # a client can put `status=200` in anything that gets logged.
            spare = {k: v for k, v in parse_text(text).items() if k != "message"}
        spare_index = self._index(spare)

        zone = self.zone or datetime.timezone.utc
        ts = parse_time(when, zone) if when is not None else None
        if ts is None:
            for name in [self.mapping["time"]] if "time" in self.mapping else ALIASES["time"]:
                ts = parse_time(fields[index[name]] if name in index else spare.get(spare_index.get(name)), zone)
                if ts is not None:
                    break
        if ts is None:
            return None

        found = {k: self._find(k, fields, index) for k in (*KINDS, "route", "method", "status", "action", "trace")}
        for kind, (path, _) in found.items():
            if path is None and spare:
                found[kind] = self._find(kind, spare, spare_index)
        _, request = self._find("request", fields, index)
        line = REQUEST_LINE.match(str(request or ""))
        method = str(found["method"][1] or (line.group(1) if line else "")).upper()[:10]
        url = found["route"][1] or (line.group(2) if line else None)
        action = redact(found["action"][1] or ("login" if self.logins and not url else ""), 500)
        route, resource = split_route(str(url)) if url else (action or None, None)
        status = int(found["status"][1]) if found["status"][1] else None
        words = f"{action} {text}"
        supplied = (found["agent"][1], found["user"][1], url)
        is_auth = bool(AUTH.search(route or "") or (not url and AUTH.search(words)))
        if is_auth and route is None:
            route = "(login)"

        return {"ts": ts, "route": route, "method": method if method.isalpha() else "", "resource": resource,
                "status": status, "outcome": outcome_of(status, words, is_auth, supplied), "is_auth": is_auth,
                "probe": probe_of(str(url)) if url else None,
                "signup": int(method not in ("GET", "HEAD", "OPTIONS") and bool(SIGN_UP.search(route or ""))),
                "trace": str(found["trace"][1] or "")[:200] or None,
                "identities": self._identities(found, fields, text, index)}

    def _identities(self, found, fields, text, index):
        ids = {}
        path, ip = found["ip"]
        if ip is None:                            # by the shape of the value
            for p, v in fields.items():
                if isinstance(v, str) and IPV4.fullmatch(v.strip()) and not NOT_THE_CLIENT.search(p.lower()):
                    path, ip = p, parse_ip(v)
                    break
            else:
                hits = set(IPV4.findall(text))
                if len(hits) == 1:
                    path, ip = "(message text)", parse_ip(hits.pop())
        if ip:
            ids["ip"] = ip[0]
            self._place(ip[0], fields, index)
            self._count("ip", path)
        path, user = found["user"]
        if user is None:
            m = EMAIL.search(text) if "@" in text else None
            path, user = ("(message text)", m.group()) if m else (None, None)
        if user is not None:
            ids["user"] = str(user).strip().lower()[:200]
            self._count("user", path)
        path, session = found["session"]
        if session is not None:                   # may be a credential: keep a hash only
            ids["session"] = "sha256:" + hashlib.sha256(str(session).encode()).hexdigest()[:24]
            self._count("session", path)
        path, agent = found["agent"]
        if agent is not None:
            ids["agent"] = str(agent)[:300]
            self._count("agent", path)
        return ids

    def _place(self, address, fields, index):
        known = self.places.setdefault(address, {})
        if len(known) == len(PLACES):
            return
        for key, names in PLACES.items():
            path = next((index[n] for n in names if n in index and not NOT_THE_CLIENT.search(index[n].lower())), None)
            if path and str(fields[path]).strip().lower() not in PLACEHOLDERS:
                known.setdefault(key, str(fields[path])[:200])

    def _count(self, kind, path):
        key = (kind, redact(path, 80))
        self.used[key] = self.used.get(key, 0) + 1


# --- store ------------------------------------------------------------------

SCHEMA = """
CREATE TABLE events(id INTEGER PRIMARY KEY, period INT, ts REAL, file INT, line INT, source TEXT,
  route TEXT, method TEXT, resource TEXT, status INT, outcome TEXT, is_auth INT, probe TEXT, signup INT, trace TEXT, joined INT DEFAULT 0, copies TEXT DEFAULT '',
  user TEXT, session TEXT, ip TEXT, agent TEXT);
CREATE INDEX by_trace ON events(trace) WHERE trace IS NOT NULL;
CREATE TABLE seen(uid TEXT PRIMARY KEY) WITHOUT ROWID;
"""
INDEXES = "".join(f"CREATE INDEX by_{k} ON events({k}, ts) WHERE {k} IS NOT NULL;" for k in KINDS)


def open_store(path):
    db = sqlite3.connect(path)
    db.execute("PRAGMA synchronous=OFF")
    db.execute("PRAGMA journal_mode=OFF")
    db.executescript(SCHEMA)
    db.row_factory = sqlite3.Row
    return db


def load(db, paths, normaliser, read, start=None, end=None, period=0):
    """Read the files into the store; `read(path, notes, normaliser)` yields their records. Returns one coverage dict per file."""
    coverage = []
    for number, path in enumerate(paths):
        notes = {}
        info = {"file": number + 1, "sources": set(), "records": 0, "events": 0, "unread": 0,
                "outside": 0, "merged": 0, "first": None, "last": None}
        for line, source, when, uid, fields in read(path, notes, normaliser):
            info["records"] += 1
            info["sources"].add(source)
            try:
                event = normaliser.event(when, fields) if fields is not None else None
            except (ValueError, TypeError, AttributeError, OverflowError):
                event = None                      # one bad record must not end the analysis
            if event is None:
                info["unread"] += 1
                continue
            ts = event["ts"]
            info["first"] = min(info["first"] or ts, ts)
            info["last"] = max(info["last"] or ts, ts)
            if (start and ts < start) or (end and ts > end):
                info["outside"] += 1
                continue
            if uid is not None:                   # pages of an export may overlap
                key = f"{period}:{source}:{uid}"
                if db.execute("INSERT OR IGNORE INTO seen VALUES(?)", (key,)).rowcount == 0:
                    info["merged"] += 1
                    continue
            if _merge(db, event, source, period):
                info["merged"] += 1
                continue
            ids = event["identities"]
            db.execute(
                "INSERT INTO events(period,ts,file,line,source,route,method,resource,status,outcome,is_auth,"
                "probe,signup,trace,user,session,ip,agent) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                (period, ts, number + 1, line, source, event["route"], event["method"], event["resource"],
                 event["status"], event["outcome"], event["is_auth"], event["probe"], event["signup"], event["trace"],
                 ids.get("user"), ids.get("session"), ids.get("ip"), ids.get("agent")))
            info["events"] += 1
        info["partial"] = bool(notes.get("partial"))
        info["pages"], info["more"] = notes.get("pages", 0), notes.get("more", 0)
        info["gaps"], info["remarks"] = notes.get("gaps", []), notes.get("remarks", [])
        info["no_zone"] = bool(notes.get("no_zone")) and normaliser.zone is None
        coverage.append(info)
    db.commit()
    if any(i["no_zone"] for i in coverage) and (len(paths) > 1 or start or end):
        sys.exit("investigate: a table has times without a time zone, so it cannot be compared with another file or cut by "
                 "--from/--to. Say which one with --timezone (UTC, -03:00 or America/Sao_Paulo)")
    return coverage


def _merge(db, event, source, period):
    """Applications log one request on several lines ("started", "completed"),
    and two tools may hold the same request. Join them by request id, but only
    two halves that fit: a client can send the same request id on every call to
    look like a single one."""
    if not event["trace"]:
        return False
    row = db.execute(
        "SELECT * FROM events WHERE trace=? AND period=? AND ABS(ts-?)<=? ORDER BY id DESC LIMIT 1",
        (event["trace"], period, event["ts"], MERGE_SECONDS)).fetchone()
    if row is None:
        return False
    ids = event["identities"]
    pairs = [(row["route"], event["route"]), (row["resource"], event["resource"])]
    pairs += [(row[k], ids.get(k)) for k in ("user", "session", "ip")]
    if any(a != b for a, b in pairs if a is not None and b is not None):
        return False
    known = row["outcome"] != UNKNOWN
    is_detail = event["route"] is None            # a line inside the request, not a call
    completes = not row["joined"] and known != (event["outcome"] != UNKNOWN)
    is_copy = row["source"] != source and row["status"] == event["status"] and source not in row["copies"].split()
    if not (is_detail or completes or is_copy):
        return False
    db.execute(
        "UPDATE events SET joined=MAX(joined,?), copies=copies||?, route=COALESCE(route,?), resource=COALESCE(resource,?), method=COALESCE(NULLIF(method,''),?),"
        " status=COALESCE(status,?), outcome=?, is_auth=MAX(is_auth,?), probe=COALESCE(probe,?), signup=MAX(signup,?), user=COALESCE(user,?),"
        " session=COALESCE(session,?), ip=COALESCE(ip,?), agent=COALESCE(agent,?) WHERE id=?",
        (not is_detail, f"{source} " if is_copy else "", event["route"], event["resource"], event["method"], event["status"],
         row["outcome"] if known else event["outcome"], event["is_auth"], event["probe"], event["signup"],
         ids.get("user"), ids.get("session"), ids.get("ip"), ids.get("agent"), row["id"]))
    return True
