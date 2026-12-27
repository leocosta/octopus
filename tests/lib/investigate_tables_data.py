"""CSV, Excel and gzip versions of the traffic in investigate_logs.py: write_all(out, rows).
Every name and address is made up."""

import csv
import datetime
import gzip
import io
import os
import zipfile
from xml.sax.saxutils import escape

EPOCH = datetime.datetime(1899, 12, 30)


def _when(row):
    return datetime.datetime.fromisoformat(row["timestamp"].replace("Z", "+00:00")).replace(tzinfo=None)


def _csv(header, rows, delimiter=","):
    out = io.StringIO(newline="")
    writer = csv.writer(out, delimiter=delimiter)
    writer.writerow(header)
    writer.writerows(rows)
    return out.getvalue()


def _sheet(rows, date_columns=()):
    """Inline strings, numbers, and dates as serial numbers with the date style."""
    body = []
    for n, cells in enumerate(rows, 1):
        xml = []
        for c, value in enumerate(cells):
            ref = f"{chr(65 + c)}{n}"
            if value is None:
                continue
            if isinstance(value, datetime.datetime):
                xml.append(f'<c r="{ref}" s="1"><v>{(value - EPOCH) / datetime.timedelta(days=1):.11f}</v></c>')
            elif isinstance(value, int):
                xml.append(f'<c r="{ref}"><v>{value}</v></c>')
            else:
                xml.append(f'<c r="{ref}" t="inlineStr"><is><t>{escape(value)}</t></is></c>')
        body.append(f'<row r="{n}">{"".join(xml)}</row>')
    return ('<?xml version="1.0"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
            + "".join(body) + "</sheetData></worksheet>")


STYLES = ('<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="1">'
          '<numFmt numFmtId="164" formatCode="dd/mm/yyyy\\ hh:mm:ss"/></numFmts><cellXfs count="2"><xf numFmtId="0"/>'
          '<xf numFmtId="164"/></cellXfs></styleSheet>')


def _xlsx(path, sheets, prolog=""):
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("xl/workbook.xml", '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"/>')
        z.writestr("xl/styles.xml", STYLES)
        for n, sheet in enumerate(sheets, 1):
            z.writestr(f"xl/worksheets/sheet{n}.xml", sheet.replace("<worksheet", prolog + "<worksheet", 1))


def write_all(out, rows):
    os.makedirs(out)

    def save(name, text, encoding="utf-8"):
        with open(os.path.join(out, name), "w", encoding=encoding, newline="") as fh:
            fh.write(text)

    plain = ["timestamp", "client_ip", "method", "path", "status_code", "user_agent", "userId"]
    values = [[r.get(k) for k in plain] for r in rows]
    save("plain.csv", _csv(plain, values))
    save("bom.csv", _csv(plain, values, ";"), "utf-8-sig")
    save("wide.csv", _csv(plain, values, "\t"), "utf-16")
    save("tabs.tsv", _csv(plain, values, "\t"))
    with gzip.open(os.path.join(out, "plain.csv.gz"), "wt", newline="") as fh:
        fh.write(_csv(plain, values))

    pt = ["Data/Hora", "Endereço IP", "Método", "Caminho", "Código HTTP", "Navegador", "Usuário"]
    local = [[_when(r).strftime("%d/%m/%Y %H:%M:%S.%f")[:-3], *v[1:]] for r, v in zip(rows, values)]
    save("portuguese.csv", "Relatório de acessos;;;\r\nGerado pelo suporte;;;\r\n\r\n" + _csv(pt, local, ";"), "cp1252")
    save("split.csv", _csv(["Data", "Hora", *pt[1:]], [[v[0][:10], v[0][11:], *v[1:]] for v in local]))
    save("us.csv", _csv(["Date", *plain[1:]], [[_when(r).strftime("%m/%d/%Y %I:%M:%S.%f %p"), *v[1:]] for r, v in zip(rows, values)]))
    save("kibana.csv", _csv(["@timestamp", "source.ip", "http.request.method", "url.path", "http.response.status_code", "user_agent.original", "user.name"],
                            [[_when(r).strftime("%b %d, %Y @ %H:%M:%S.%f")[:-3], *v[1:]] for r, v in zip(rows, values)]))
    save("header-zone.csv", _csv(["Date (GMT-3)", *plain[1:]], [[(_when(r) - datetime.timedelta(hours=3)).strftime("%Y-%m-%d %H:%M:%S.%f"), *v[1:]] for r, v in zip(rows, values)]))
    ambiguous = [["03/02/2026 " + v[0][11:], *v[1:]] for v in local]
    save("ambiguous.csv", _csv(pt, ambiguous))
    save("odd-names.csv", _csv(["Quando", "Origem", "Verbo", "Alvo", "Retorno", "Programa", "Pessoa"], values))
    save("words.csv", _csv(["Data/Hora", "Evento", "Usuário", "IP de origem", "Resultado"],
                           [[v[0], "Login", v[6], v[1], "Falha" if v[4] == 401 else "Sucesso"] for v in local if v[3] == "/api/login"]))
    save("sign-ins.csv", _csv(["Date (UTC)", "Username", "IP address", "Status"],
                              [[v[0], v[6], v[1], "Failure" if v[4] == 401 else "Success"] for v in values if v[3] == "/api/login"]))
    save("totals.csv", _csv(["Hora", "IP", "Total de tentativas"], [[f"2026-01-15 {h:02d}:00:00", "203.0.113.9", 900] for h in range(24)]))
    save("no-time.csv", _csv(["IP", "Usuário", "Tentativas"], [["203.0.113.9", "x@example.com", 90]] * 30))
    save("only-day.csv", _csv(["Data", "IP", "Caminho"], [["2026-01-15", "203.0.113.9", "/a"]] * 30))
    lines = _csv(plain, values).split("\r\n")
    lines[3] += '"'                                                       # shifts nothing
    lines[5] = lines[5].replace("Mozilla", '"Mozilla', 1).replace('""Mozilla', '"Mozilla')
    save("extra-cells.csv", "\r\n".join(ln + ",x,y,z" if n > 1 and n % 3 == 0 and ln else ln for n, ln in enumerate(lines)))
    head = "\r\n".join(lines[:3]) + '\r\n2026-01-15T14:00:09Z,203.0.113.9,GET,/a,200,"open'
    save("open-quote.csv", head + "\r\n" + "\r\n".join(ln.replace('"', "") for ln in lines[6:]))
    save("logfmt-with-commas.log", "".join(f'time={r["timestamp"]} ip={r["client_ip"]} method={r["method"]} path={r["path"]} status={r["status_code"]} tags=a,b,c\n' for r in rows))

    dated = [[_when(r), *v[1:]] for r, v in zip(rows, values)]
    _xlsx(os.path.join(out, "book.xlsx"), [_sheet([["Notes about the case"]]), _sheet([["Report"], pt, *dated])])
    _xlsx(os.path.join(out, "doctype.xlsx"), [_sheet([pt, *dated[:5]])], '<!DOCTYPE x [<!ENTITY a "b">]>')
    with zipfile.ZipFile(os.path.join(out, "other.zip"), "w") as z:
        z.writestr("a.log", "x")
    with open(os.path.join(out, "old.xls"), "wb") as fh:
        fh.write(b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1" + b"\0" * 600)
    with open(os.path.join(out, "cut.gz"), "wb") as fh:
        fh.write(gzip.compress(_csv(plain, values).encode())[:400])
