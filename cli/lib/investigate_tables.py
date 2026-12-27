"""CSV and Excel exports → records. Finds the header, the separator, the encoding and
the date format. What the file leaves open is asked for, never guessed."""

import codecs
import csv
import gzip
import io
import itertools
import re
import sys
import tempfile
import zipfile
import zlib
from xml.parsers import expat

import investigate_events as ev
from investigate_xlsx import Workbook

SAMPLE = 65536
HEADER_ROWS = 20             # titles that may come before the header
MAX_UNPACKED = 4 * 1024 ** 3
MAX_CELL_LINES = 20          # more in one cell means that a quote was left open
MAX_TIME = 80                # no written time is longer
DELIMITERS = ",;\t|"

DAY = ["date", "data", "fecha", "dia", "day", "eventdate"]
CLOCK = ["time", "hora", "horario", "hour", "eventtime"]
TIME = [*ev.ALIASES["time"], "datahora", "dataehora", "datahoraevento", "datetime", "fechahora", "fechayhora", "timegenerated",
        "createdat", "created", "criadoem", "loggedat", "occurredat", "quando", "horario", "hora", "data", "fecha", "eventtimestamp"]
RESULT = {"result", "resultado", "outcome", "status", "situacao", "estado", "reason", "motivo", "error", "erro", "failurereason",
          "resultreason", "errormessage", "mensagemdeerro"}
TOTALS = re.compile(r"(?:count|total|quantidade|qtde?|tentativas|attempts|occurrences|ocorrencias|cantidad|intentos|hits|requests)(?:de.*|of.*)?")

ZONE = r"(Z|UTC|GMT|[+\-]\d\d:?\d\d)"
CLOCK_PART = r"(\d{1,2})[:h](\d\d)(?::(\d\d))?(?:[.,](\d{1,9}))?\s*([AaPp]\.?[Mm]\.?)?\s*" + ZONE + "?"
BETWEEN = r"(?:[\sT,@]|às|as|at)+"
YEAR_FIRST = re.compile(r"(\d{4})[/.\-](\d{1,2})[/.\-](\d{1,2})(?:" + BETWEEN + CLOCK_PART + ")?")
YEAR_LAST = re.compile(r"(\d{1,2})([/.\-])(\d{1,2})\2(\d{4}|\d\d)(?:" + BETWEEN + CLOCK_PART + ")?")
MONTH_NAME = re.compile(r"([A-Za-z]{3})[a-z]*\.? (\d{1,2}), (\d{4})(?:" + BETWEEN + CLOCK_PART + ")?")
MONTHS = "jan feb mar apr may jun jul aug sep oct nov dec".split()
HEADER_ZONE = re.compile(r"\b(?:UTC|GMT)\s*(?:([+\-])\s*(\d{1,2})(?::?(\d\d))?)?", re.I)


class TableError(ValueError):
    """The user has to choose something, or the file cannot be used."""


# --- opening ------------------------------------------------------------------

def open_export(path):
    """The file as bytes, unpacked when it is gzip."""
    fh = open(path, "rb")
    if fh.read(2) != b"\x1f\x8b":
        fh.seek(0)
        return fh
    fh.seek(0)
    plain, size = tempfile.TemporaryFile(), 0     # no name on disk, gone when closed
    try:
        with fh, gzip.open(fh) as packed:
            while chunk := packed.read(1 << 20):
                size += len(chunk)
                if size > MAX_UNPACKED:
                    raise TableError("it unpacks to more than 4 GB")
                plain.write(chunk)
    except (OSError, EOFError, zlib.error):
        raise TableError("the compressed file is damaged or cut") from None
    plain.seek(0)
    return plain


def encoding_of(sample):
    if sample.startswith(codecs.BOM_UTF8):
        return "utf-8-sig"
    if sample.startswith((codecs.BOM_UTF16_LE, codecs.BOM_UTF16_BE)):
        return "utf-16"
    return "utf-8"


def _table_encoding(fh, found):
    """An old Windows export is not valid UTF-8 somewhere, perhaps far from the start."""
    if found != "utf-8":
        return found
    decoder = codecs.getincrementaldecoder("utf-8")()
    fh.seek(0)
    try:
        while chunk := fh.read(1 << 20):
            decoder.decode(chunk)
        decoder.decode(b"", True)
        return found
    except UnicodeDecodeError:
        return "cp1252"


# --- finding the table ----------------------------------------------------------

def read(path, notes, options):
    """The records of an export of any kind; what cannot be read ends the command."""
    try:
        fh = open_export(path)
        rows = _table(fh, path, options, notes)
        if rows is not None:
            with fh:
                yield from rows
            return
    except (ValueError, OSError, expat.ExpatError, zipfile.BadZipFile) as exc:
        reason = exc if type(exc) in (TableError, ValueError) else f"the file is damaged ({type(exc).__name__})"
        sys.exit(f"investigate: cannot read {path}: {reason}")
    fh.seek(0)
    encoding = encoding_of(fh.read(4))
    fh.seek(0)
    yield from ev.read_records(io.TextIOWrapper(fh, encoding=encoding, errors="replace"), notes)


def _table(fh, path, options, notes):
    """An iterator over the rows as (line, source, time, None, fields), or None when
    the file is not a table."""
    fh.seek(0)
    sample = fh.read(SAMPLE)
    fh.seek(0)
    if sample.startswith(b"\xd0\xcf\x11\xe0"):
        raise TableError("an old .xls file or a protected workbook: save it as .xlsx, without a password")
    if sample.startswith(b"PK\x03\x04"):
        return _workbook(fh, options, notes)
    encoding = encoding_of(sample)
    if b"\n" not in sample and b"\r" not in sample:
        return None
    text = sample.decode(encoding, "ignore")
    if text.lstrip()[:1] in ("{", "["):
        return None
    encoding = _table_encoding(fh, encoding)
    text = sample.decode(encoding, "ignore")
    best = (0, None, None)
    for delimiter in DELIMITERS:
        rows = _safe(csv.reader(io.StringIO(text, newline=""), delimiter=delimiter), HEADER_ROWS)
        at, score = _header(rows, options)
        if score > best[0]:
            best = (score, delimiter, at)
    if best[0] < 2:
        named = path.lower().removesuffix(".gz").endswith((".csv", ".tsv"))
        if named:
            _no_time(max((_safe(csv.reader(io.StringIO(text, newline=""), delimiter=d), 1)[0:1] or [[]] for d in DELIMITERS),
                         key=lambda r: len(r[0]) if r else 0)[0])
        return None
    _, delimiter, at = best

    def rows():
        fh.seek(0)
        stream = io.TextIOWrapper(fh, encoding=encoding, errors="replace", newline="")
        try:
            yield from _csv_rows(csv.reader(stream, delimiter=delimiter))
        finally:
            stream.detach()
    return _records(rows, at, "csv", options, notes)


def _safe(reader, count):
    rows = []
    try:
        for row in itertools.islice(reader, count):
            rows.append(row)
    except csv.Error:
        pass
    return rows


def _csv_rows(reader):
    csv.field_size_limit(ev.MAX_LINE)
    while True:
        before = reader.line_num
        try:
            row = next(reader)
        except StopIteration:
            return
        except csv.Error:
            row = None
        lines = reader.line_num - before
        if row is None or any(cell.count("\n") > MAX_CELL_LINES for cell in row):
            for n in range(max(1, lines)):        # each lost line counts as unread
                yield before + n + 1, None
        else:
            yield reader.line_num, row


def _names(options):
    known = {name for names in ev.ALIASES.values() for name in names} | set(TIME) | RESULT
    return known | set(options.mapping.values())


def _header(rows, options):
    """(position, how many columns are known) of the first row that names the most."""
    known, best = _names(options), (None, 0)
    for at, row in enumerate(rows):
        score = len({_plain(c) for c in row} & known) if len(row) > 1 else 0
        if score > best[1]:
            best = (at, score)
    return best


def _plain(cell):
    """A column name to compare: `Date (UTC)` is `date`."""
    return ev.norm(re.sub(r"\([^)]*\)", "", cell)) or ev.norm(cell)


def _workbook(fh, options, notes):
    try:
        book = Workbook(fh)
        found, empty = [], []
        for sheet in book.sheets:
            at, score = _header([r for _, r in itertools.islice(book.rows(sheet), HEADER_ROWS)], options)
            (found if score >= 2 else empty).append((sheet, at))
    except (zipfile.BadZipFile, expat.ExpatError, KeyError, RuntimeError, OSError, EOFError) as exc:
        raise TableError(f"the workbook is damaged ({type(exc).__name__})") from None
    if not found:
        first = next(book.rows(book.sheets[0]), (0, []))[1] if book.sheets else []
        _no_time(first)
    if empty:
        notes.setdefault("remarks", []).append("no table in sheet " + ", ".join(str(s) for s, _ in empty) + ".")
    return itertools.chain.from_iterable(
        _records(lambda sheet=sheet: book.rows(sheet), at, "excel", options, notes) for sheet, at in found)


# --- rows → records ---------------------------------------------------------------

def _no_time(header):
    columns = ", ".join(ev.redact(c.strip(), 40) for c in header[:40] if c.strip()) if _is_header(header) else ""
    raise TableError("no column with the time of each call was recognised. " + (f"Columns: {columns}. " if columns else "")
                     + "Name it with --map time=<column>. A table of totals cannot be analysed.")


def _is_header(row):
    """Names, not data: a value of a row must not reach the terminal."""
    return bool(row) and not any(re.search(r"\d{3}|@", c) for c in row)


def _records(rows, at, source, options, notes):
    header = next(itertools.islice(rows(), at, None))[1]
    names, seen = [], {}
    for n, cell in enumerate(header):
        name = cell.strip()[:200] or f"column {n + 1}"
        seen[name] = seen.get(name, 0) + 1
        names.append(name if seen[name] == 1 else f"{name} {seen[name]}")
    plain = [_plain(n) for n in names]
    columns = _time_columns(plain, options)
    if not columns:
        _no_time(header)
    zone = _header_zone(" ".join(names[c] for c in columns))

    def raw(row):
        return " ".join(row[c].strip() for c in columns if c < len(row)).strip()[:MAX_TIME]

    def body():
        return itertools.islice(rows(), at + 1, None)

    order = options.date_order or _date_order(raw(r) for _, r in body() if r)
    first = next((raw(r) for _, r in body() if r and raw(r)), "")
    if first and _has_only_day(first):
        raise TableError(f"the column {names[columns[0]]} has only the day, and the analysis needs the time of each call")
    totals = [n for n, p in zip(names, plain) if TOTALS.fullmatch(p)]
    if totals:
        notes.setdefault("gaps", []).append(
            f"the column {ev.redact(totals[0], 40)} looks like totals. Each row was read as one call, so the volume is not real.")
    actions = {*ev.ALIASES["route"], *ev.ALIASES["action"], *ev.ALIASES["text"], options.mapping.get("route"), options.mapping.get("action")}
    if not options.logins and not actions & {part for n in names for part in _endings(n)}:
        notes.setdefault("gaps", []).append("no column names the route or the event. If every row is a login, run again with --logins.")
    results = [n for n, p in enumerate(plain) if p in RESULT and n not in columns]
    texts = [n for n, p in enumerate(plain) if p in ev.ALIASES["text"]]

    for line, row in body():
        if row is not None and not any(c.strip() for c in row):
            continue
        if row is None or any(c.strip() for c in row[len(names):]):
            yield line, source, None, None, None
            continue
        when = to_iso(raw(row), order)
        if when and zone and not _has_zone(when):
            when += zone
        if when and not _has_zone(when) and not when[:9].isdigit():
            notes["no_zone"] = True
        fields = {names[n]: c for n, c in enumerate(row) if c.strip() and n not in columns}
        _add_result(fields, row, names, results, texts)
        yield line, source, when or None, None, fields if when else None


def _endings(name):
    parts = name.split(".")
    return {ev.norm("".join(parts[-n:])) for n in (1, 2, 3)} | {_plain(name)}


def _add_result(fields, row, names, results, texts):
    """`Result: Failure` is what the application says of the call."""
    said = " ".join(row[n].strip() for n in results if n < len(row) and not row[n].strip().isdigit())
    if not said:
        return
    text = next((names[n] for n in texts if names[n] in fields), "message")
    if not fields.get(text, "").startswith("{"):
        fields[text] = f"{fields.get(text, '')} {said}".strip()


def _time_columns(plain, options):
    if "time" in options.mapping:
        wanted = options.mapping["time"]
        return [n for n, p in enumerate(plain) if p == wanted][:1]
    day = next((plain.index(n) for n in DAY if n in plain), None)
    clock = next((plain.index(n) for n in CLOCK if n in plain), None)
    if day is not None and clock is not None:
        return [day, clock]
    for name in TIME:
        if name in plain:
            return [plain.index(name)]
    return []


# --- dates -------------------------------------------------------------------------

def _header_zone(name):
    m = HEADER_ZONE.search(name)
    if not m:
        return ""
    return f"{m.group(1)}{int(m.group(2)):02d}:{m.group(3) or '00'}" if m.group(1) else "Z"


def _date_order(values):
    seen = None
    for value in values:
        m = YEAR_LAST.match(value)
        if not m:
            continue
        seen = value
        if m.group(2) == "." or int(m.group(1)) > 12:
            return "dmy"
        if int(m.group(3)) > 12:
            return "mdy"
    if seen:
        raise TableError("the dates can be read in two ways, such as 03/02 for 3 February or March 2. Say which with "
                         "--date-order dmy (day first) or --date-order mdy (month first)")
    return "dmy"


def _split(text, order):
    """((year, month, day), clock groups) of a written date, or None."""
    if m := YEAR_FIRST.fullmatch(text):
        return m.group(1, 2, 3), m.groups()[3:]
    if m := YEAR_LAST.fullmatch(text):
        first, second, year = m.group(1, 3, 4)
        day, month = (first, second) if order != "mdy" else (second, first)
        return (year if len(year) == 4 else f"20{year}", month, day), m.groups()[4:]
    if (m := MONTH_NAME.fullmatch(text)) and m.group(1).lower() in MONTHS:
        return (m.group(3), MONTHS.index(m.group(1).lower()) + 1, m.group(2)), m.groups()[3:]
    return None


def _has_only_day(text):
    found = _split(text, "dmy")
    return bool(found) and found[1][0] is None


def _has_zone(text):
    return bool(re.search(r"\d\d:\d\d.*(?:Z|[+\-]\d\d:?\d\d)$", text)) or bool(re.search(r" [+\-]\d{4}$", text))


def to_iso(text, order):
    """A written date in the form parse_time reads. Anything else is left as it is."""
    found = _split(text, order)
    if not found:
        return text
    (year, month, day), (hour, minute, second, fraction, half, zone) = found
    if hour is None:
        return ""
    hour = int(hour)
    if half:
        hour = hour % 12 + (12 if half[0] in "Pp" else 0)
    zone = "" if not zone else "Z" if zone in ("Z", "UTC", "GMT") else zone
    return f"{year}-{int(month):02d}-{int(day):02d} {hour:02d}:{minute}:{second or '00'}.{fraction or '0'}{zone}"
