#!/usr/bin/env python3
"""Prepares the OWNCHK harness in WORK (argv[1]) from the original sources, without CICS:
- cpy/CSOWNPDY.cpy: app/cpy/CSOWNPDY.cpy verbatim, each EXEC CICS READ turned into a CALL to the
  CICSREAD stub (USRSEC / CCXREF / CXACAIX served from the seed data) and DFHRESP(x) into its value;
- USRSEC.dat (instream rows of app/jcl/DUSRSECJ.jcl) and CARDXREF.dat (app/data/ASCII/cardxref.txt);
- syntax/<PGM>.cbl: the four programs with every EXEC CICS block replaced by CONTINUE, for a
  GnuCOBOL syntax check of the wiring;
- WIRING.txt: one W| line per program/paragraph that must run 9900-CHECK-OWNERSHIP before any
  file I/O and leave the paragraph (or exclude the record) when access is denied."""
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[8]
APP = REPO / "app"
WORK = Path(sys.argv[1])
RESP = {"NORMAL": "0", "NOTFND": "13", "DUPKEY": "15"}


def arg(block, name):
    return re.search(name + r"\s*\(([^)]*)\)", block).group(1).strip()


def cics_read_to_call(m):
    block = m.group(0)
    indent = " " * (len(m.group(1)))
    return (f"{indent}CALL 'CICSREAD' USING {arg(block, 'DATASET')}\n"
            f"{indent}     {arg(block, 'RIDFLD')}\n"
            f"{indent}     {arg(block, 'INTO')}\n"
            f"{indent}     {arg(block, 'RESP')}\n"
            f"{indent}END-CALL")


def dfhresp(s):
    return re.sub(r"DFHRESP\((\w+)\)", lambda m: RESP[m.group(1)], s)


(WORK / "cpy").mkdir(parents=True, exist_ok=True)
(WORK / "syntax").mkdir(parents=True, exist_ok=True)

pd = (APP / "cpy/CSOWNPDY.cpy").read_text()
pd = re.sub(r"^( *)EXEC CICS READ\b.*?END-EXEC", cics_read_to_call, pd, flags=re.S | re.M)
assert "EXEC CICS" not in pd, "unsupported EXEC CICS in CSOWNPDY"
(WORK / "cpy/CSOWNPDY.cpy").write_text(dfhresp(pd))

jcl = (APP / "jcl/DUSRSECJ.jcl").read_text().splitlines()
start = jcl.index("//SYSUT1   DD *") + 1
rows = jcl[start:jcl.index("/*", start)]
(WORK / "USRSEC.dat").write_text("".join(r.ljust(80) + "\n" for r in rows))
(WORK / "CARDXREF.dat").write_text((APP / "data/ASCII/cardxref.txt").read_text())

for cpy in (APP / "cpy").glob("*.cpy"):
    if cpy.name != "CSOWNPDY.cpy":
        text = re.sub(r"EXEC\s+CICS.*?END-EXEC", "CONTINUE", cpy.read_text(), flags=re.S)
        (WORK / "syntax" / cpy.name).write_text(dfhresp(text))
(WORK / "syntax/CSOWNPDY.cpy").write_text(
    re.sub(r"DFHRESP\(\w+\)", "0",
           re.sub(r"EXEC\s+CICS.*?END-EXEC", "CONTINUE",
                  (APP / "cpy/CSOWNPDY.cpy").read_text(), flags=re.S)))

TARGETS = [
    ("COACTVWC", "9000-READ-ACCT", "exit"),
    ("COACTUPC", "9000-READ-ACCT", "exit"),
    ("COACTUPC", "9600-WRITE-PROCESSING", "exit"),
    ("COCRDLIC", "9500-FILTER-RECORDS", "exclude"),
    ("COCRDUPC", "9000-READ-DATA", "exit"),
    ("COCRDUPC", "9200-WRITE-PROCESSING", "exit"),
]


def code_lines(text):
    out = []
    for line in text.splitlines():
        if len(line) > 6 and line[6] in "*/":
            continue
        out.append(line[7:72].strip() if len(line) > 7 else "")
    return out


wiring = []
for pgm in sorted({t[0] for t in TARGETS}):
    src = (APP / f"cbl/{pgm}.cbl").read_text()
    lines = code_lines(src)
    copies = {c: any(l.startswith(f"COPY {c}") for l in lines) for c in ("CSOWNWSY", "CSOWNPDY")}
    wiring.append(f"W|{pgm}|COPY|" + ("OK" if all(copies.values()) else
                  "MISSING " + ",".join(c for c, ok in copies.items() if not ok)))
    for _, para, mode in [t for t in TARGETS if t[0] == pgm]:
        i = lines.index(f"{para}.")
        j = lines.index(f"{para}-EXIT.")
        body = lines[i + 1:j]
        check = next((k for k, l in enumerate(body) if l.startswith("PERFORM 9900-CHECK-OWNERSHIP")), None)
        io = next((k for k, l in enumerate(body)
                   if l.startswith("EXEC CICS") or re.match(r"PERFORM 9[0-8]", l)), len(body))
        if check is None:
            verdict = "NO-CHECK"
        elif check > io:
            verdict = "CHECK-AFTER-IO"
        else:
            denied = next((k for k in range(check, len(body)) if body[k] == "IF OWN-ACCESS-DENIED"), None)
            end = next((k for k in range(denied or 0, len(body)) if body[k] == "END-IF"), None)
            branch = body[denied:end] if denied is not None and end is not None else []
            want = (f"GO TO {para}-EXIT" if mode == "exit" else "SET WS-EXCLUDE-THIS-RECORD TO TRUE")
            verdict = "CHECK-BEFORE-IO" if any(want in b for b in branch) else "DENIAL-NOT-ENFORCED"
        wiring.append(f"W|{pgm}|{para}|{verdict}")
(WORK / "WIRING.txt").write_text("\n".join(wiring) + "\n")
