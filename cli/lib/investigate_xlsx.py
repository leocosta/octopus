"""Sheets of an .xlsx workbook as rows of text, with the standard library only.

A workbook comes from someone else: parts are read with a size limit, and one that
declares entities is refused."""

import datetime
import re
import zipfile
from xml.parsers import expat

MAX_PART = 2 * 1024 ** 3
MAX_STRINGS = 512 * 1024 ** 2
CHUNK = 1 << 20
BUILT_IN = {14: "date", 15: "date", 16: "date", 17: "date", 18: "time", 19: "time", 20: "time", 21: "time", 22: "both",
            45: "time", 46: "time", 47: "time"}
SHEET = re.compile(r"xl/worksheets/sheet(\d+)\.xml")


class Workbook:
    def __init__(self, fh):
        self.zip = zipfile.ZipFile(fh)
        self.names = set(self.zip.namelist())
        if "xl/workbook.xml" not in self.names:
            raise ValueError("this is a zip, not an Excel workbook: unpack it first")
        self.sheets = sorted(int(m.group(1)) for n in self.names if (m := SHEET.fullmatch(n)))
        self.epoch = datetime.datetime(1899, 12, 30)
        self.styles, self.strings = [], []
        self._read_workbook()
        self._read_styles()
        self._read_strings()

    def _parse(self, part, start, end=None, text=None):
        """Feed a part to the handlers, yielding after each chunk."""
        parser = expat.ParserCreate(namespace_separator=" ")
        parser.buffer_text = True

        def refuse(*_):
            raise ValueError("it declares a document type, which no spreadsheet does")

        parser.StartDoctypeDeclHandler = refuse
        parser.StartElementHandler = lambda name, attrs: start(name.rpartition(" ")[2], attrs)
        if end:
            parser.EndElementHandler = lambda name: end(name.rpartition(" ")[2])
        if text:
            parser.CharacterDataHandler = text
        size = 0
        with self.zip.open(part) as fh:
            while chunk := fh.read(CHUNK):
                size += len(chunk)
                if size > MAX_PART:
                    raise ValueError("a sheet is too large")
                parser.Parse(chunk, False)
                yield
        parser.Parse(b"", True)
        yield

    def _read_workbook(self):
        def start(name, attrs):
            if name == "workbookPr" and attrs.get("date1904") in ("1", "true"):
                self.epoch = datetime.datetime(1904, 1, 1)
        for _ in self._parse("xl/workbook.xml", start):
            pass

    def _read_styles(self):
        """What each cell style shows: a date, a time, both, or a plain number."""
        formats, inside = dict(BUILT_IN), []

        def start(name, attrs):
            if name == "numFmt":
                code = re.sub(r'"[^"]*"|\\.|\[[^\]]*\]', "", attrs.get("formatCode", "")).lower()
                day, clock = bool(re.search("[yd]", code)), bool(re.search("[hs]", code))
                formats[int(attrs["numFmtId"])] = "both" if day and clock else "date" if day else "time" if clock else None
            elif name == "cellXfs":
                inside.append(1)
            elif name == "xf" and inside:
                self.styles.append(formats.get(int(attrs.get("numFmtId", 0))))

        if "xl/styles.xml" in self.names:
            for _ in self._parse("xl/styles.xml", start, lambda name: inside.clear() if name == "cellXfs" else None):
                pass

    def _read_strings(self):
        state = {"text": None, "size": 0, "phonetic": False}

        def start(name, attrs):
            if name == "si":
                state["text"] = []
            state["phonetic"] = state["phonetic"] or name == "rPh"

        def end(name):
            if name == "si":
                self.strings.append("".join(state["text"]))
                state["text"] = None
            elif name == "rPh":
                state["phonetic"] = False

        def text(data):
            if state["text"] is not None and not state["phonetic"]:
                state["text"].append(data)
                state["size"] += len(data)
                if state["size"] > MAX_STRINGS:
                    raise ValueError("it holds too much text")

        if "xl/sharedStrings.xml" in self.names:
            for _ in self._parse("xl/sharedStrings.xml", start, end, text):
                pass

    def rows(self, sheet):
        """(row number, cells) of one sheet, in order."""
        done, cells = [], {}
        cell = {}

        def start(name, attrs):
            if name == "row":
                cells.clear()
                cell["row"] = int(attrs.get("r") or cell.get("row", 0) + 1)
                cell["next"] = 0
            elif name == "c":
                column = _column(attrs.get("r", "")) if attrs.get("r") else cell.get("next", 0)
                cell.update(at=column, next=column + 1, type=attrs.get("t"), style=int(attrs.get("s", 0)), text=[], open=False)
            elif name in ("v", "t"):
                cell["open"] = True

        def text(data):
            if cell.get("open"):
                cell["text"].append(data)

        def end(name):
            if name in ("v", "t"):
                cell["open"] = False
            elif name == "c" and cell["at"] < 1000:
                cells[cell["at"]] = self._show("".join(cell["text"]), cell["type"], cell["style"])
            elif name == "row":
                done.append((cell["row"], [cells.get(i, "") for i in range(max(cells, default=-1) + 1)]))

        for _ in self._parse(f"xl/worksheets/sheet{sheet}.xml", start, end, text):
            yield from done
            done.clear()

    def _show(self, value, kind, style):
        if kind == "s":
            at = int(value or -1)
            return self.strings[at] if 0 <= at < len(self.strings) else ""
        if kind in ("inlineStr", "str", "b", "e", "d") or not value:
            return value
        number = float(value)
        shown = self.styles[style] if style < len(self.styles) else None
        if shown and 0 <= number < 2958466:       # the year 9999
            when = self.epoch + datetime.timedelta(milliseconds=round(number * 86400000))
            return when.strftime({"date": "%Y-%m-%d", "time": "%H:%M:%S.%f"}.get(shown, "%Y-%m-%d %H:%M:%S.%f"))
        return str(int(number)) if number.is_integer() and abs(number) < 1e19 else value


def _column(ref):
    at = 0
    for letter in re.match(r"[A-Z]{0,3}", ref).group():
        at = at * 26 + ord(letter) - 64
    return at - 1
