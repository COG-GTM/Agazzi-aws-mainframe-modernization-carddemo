#!/usr/bin/env python3
"""Harness-only rewrite of a CICS COBOL program for GnuCOBOL (never applied to app/).

EXEC CICS file commands become CALL 'HXFILE' (flat-file KSDS emulation in hxstub.c),
RECEIVE MAP reads each input field from HX_IN_<field>, SEND MAP prints each output field as
HX|MAP|<field>|<value>, XCTL/RETURN print HX|XCTL|.. / HX|RETURN and save the COMMAREA through
HXCOMM. EIBCALEN/EIBAID come from HX_EIBCALEN / HX_AID; DFHCOMMAREA is read from
HX_COMMAREA_IN. DFHRESP(x) becomes its numeric value.
usage: cicspre.py SRC.cbl OUT.cbl BMS_COPYBOOK_DIR"""
import os, re, sys

RESP = {'NORMAL': 0, 'ERROR': 1, 'NOTFND': 13, 'DUPREC': 14, 'DUPKEY': 15,
        'INVREQ': 16, 'LENGERR': 22}
AIDS = ['ENTER', 'CLEAR', 'PF3', 'PF4', 'PF5', 'PF12']
FILE_CMDS = {'READ', 'WRITE', 'REWRITE', 'DELETE', 'UNLOCK'}

src_path, out_path, bms_dir = sys.argv[1:4]
src = open(src_path, encoding='latin-1').read().splitlines()


def bms_fields(mapset, mapname, suffix):
    text = open(os.path.join(bms_dir, mapset.upper() + '.CPY'), encoding='latin-1').read()
    rec = re.search(r'01\s+' + mapname + suffix + r'\b(.*?)(?=\n\s+01\s|\Z)', text, re.S).group(1)
    return re.findall(r'02\s+(\w+)' + suffix + r'\s+PIC\s+X\(\d+\)', rec)


def opt(text, name):
    m = re.search(r'\b' + name + r'\s*\(\s*((?:\'[^\']*\')|(?:LENGTH\s+OF\s+[\w-]+)|[\w-]+)\s*\)', text)
    return m.group(1) if m else None


def emit_stmt(lines, stmt):
    lines.append('           ' + stmt)


def translate(text):
    cmd = re.match(r'\s*EXEC\s+CICS\s+(\w+)', text).group(1).upper()
    out = []
    resp = opt(text, 'RESP')
    if cmd in FILE_CMDS:
        area = opt(text, 'INTO') or opt(text, 'FROM')
        key = opt(text, 'RIDFLD')
        emit_stmt(out, f"MOVE '{cmd}' TO HX-OP")
        emit_stmt(out, f"MOVE {opt(text, 'DATASET')} TO HX-DS")
        emit_stmt(out, f"MOVE LENGTH OF {area} TO HX-LEN" if area else "MOVE 0 TO HX-LEN")
        emit_stmt(out, f"MOVE LENGTH OF {key} TO HX-KLEN" if key else "MOVE 0 TO HX-KLEN")
        emit_stmt(out, "CALL 'HXFILE' USING HX-OP HX-DS")
        emit_stmt(out, f"    {area or 'HX-DUMMY'} HX-LEN")
        emit_stmt(out, f"    {key or 'HX-NOKEY'} HX-KLEN HX-RESP")
        if resp:
            emit_stmt(out, f"MOVE HX-RESP TO {resp}")
    elif cmd == 'RECEIVE':
        mapname = opt(text, 'MAP').strip("'")
        mapset = opt(text, 'MAPSET').strip("'")
        for f in bms_fields(mapset, mapname, 'I'):
            emit_stmt(out, f"MOVE SPACES TO {f}I OF {mapname}I")
            emit_stmt(out, f"ACCEPT {f}I OF {mapname}I")
            emit_stmt(out, f"    FROM ENVIRONMENT 'HX_IN_{f}'")
        if resp:
            emit_stmt(out, f"MOVE 0 TO {resp}")
    elif cmd == 'SEND' and opt(text, 'MAP'):
        mapname = opt(text, 'MAP').strip("'")
        mapset = opt(text, 'MAPSET').strip("'")
        emit_stmt(out, f"DISPLAY 'HX|SEND|{mapname}'")
        for f in bms_fields(mapset, mapname, 'O'):
            emit_stmt(out, f"DISPLAY 'HX|MAP|{f}|'")
            emit_stmt(out, f"    {f}O OF {mapname}O")
    elif cmd == 'SEND':
        emit_stmt(out, f"DISPLAY 'HX|TEXT|' {opt(text, 'FROM')}")
    elif cmd in ('XCTL', 'RETURN'):
        comm = opt(text, 'COMMAREA')
        if comm:
            emit_stmt(out, f"MOVE LENGTH OF {comm} TO HX-LEN")
            emit_stmt(out, f"CALL 'HXCOMM' USING 'W' {comm} HX-LEN")
        if cmd == 'XCTL':
            emit_stmt(out, f"DISPLAY 'HX|XCTL|' {opt(text, 'PROGRAM')}")
        else:
            emit_stmt(out, "DISPLAY 'HX|RETURN'")
        emit_stmt(out, "STOP RUN")
    elif cmd == 'ASSIGN':
        emit_stmt(out, 'CONTINUE')
    else:
        sys.exit(f'cicspre: unsupported EXEC CICS {cmd}')
    return out


INIT = ["       HX-INIT-PARA.",
        "           ACCEPT HX-ENV FROM ENVIRONMENT 'HX_EIBCALEN'",
        "           MOVE FUNCTION NUMVAL(HX-ENV) TO EIBCALEN",
        "           MOVE SPACES TO HX-ENV",
        "           ACCEPT HX-ENV FROM ENVIRONMENT 'HX_AID'",
        "           EVALUATE HX-ENV"]
INIT += [f"               WHEN '{a}' MOVE DFH{a} TO EIBAID" for a in AIDS]
INIT += ["           END-EVALUATE",
         "           IF EIBCALEN > 0",
         "               MOVE EIBCALEN TO HX-LEN",
         "               CALL 'HXCOMM' USING 'R' DFHCOMMAREA HX-LEN",
         "           END-IF."]
WS = ["       01 HX-EIB.",
      "          05 EIBCALEN PIC S9(4) COMP-5 VALUE 0.",
      "          05 EIBAID   PIC X VALUE SPACE.",
      "       01 HX-WORK.",
      "          05 HX-ENV   PIC X(80) VALUE SPACES.",
      "          05 HX-OP    PIC X(08).",
      "          05 HX-DS    PIC X(08).",
      "          05 HX-DUMMY PIC X(01).",
      "          05 HX-NOKEY PIC X(01).",
      "          05 HX-LEN   PIC S9(9) COMP-5.",
      "          05 HX-KLEN  PIC S9(9) COMP-5.",
      "          05 HX-RESP  PIC S9(9) COMP-5."]

out, i = [], 0
while i < len(src):
    line = src[i]
    code = line[6:72] if len(line) > 6 else ''
    comment = line[6:7] in ('*', '/')
    if not comment:
        code = re.sub(r'DFHRESP\s*\(\s*(\w+)\s*\)', lambda m: str(RESP[m.group(1)]), code)
        line = line[:6] + code
    if comment:
        out.append(line)
    elif re.search(r'\bWORKING-STORAGE\s+SECTION', code):
        out += [line] + WS
    elif re.search(r'\bLINKAGE\s+SECTION', code):
        out.append('      *' + code)
    elif re.search(r'^\s*PROCEDURE\s+DIVISION\s*\.', code):
        out += [line] + INIT
    elif re.search(r'\bEXEC\s+CICS\b', code):
        block = []
        while True:
            c = src[i][6:72]
            c = re.sub(r'DFHRESP\s*\(\s*(\w+)\s*\)', lambda m: str(RESP[m.group(1)]), c)
            block.append(c)
            if 'END-EXEC' in c:
                break
            i += 1
        text = ' '.join(block)
        period = re.search(r'END-EXEC\s*\.', text) is not None
        out += translate(text.split('END-EXEC')[0])
        if period:
            out.append('           CONTINUE.')
    else:
        out.append(line)
    i += 1

for n, l in enumerate(out):
    if len(l.rstrip()) > 72 and l[6:7] not in ('*', '/'):
        sys.exit(f'cicspre: generated line {n + 1} exceeds column 72: {l}')
open(out_path, 'w', encoding='latin-1').write('\n'.join(out) + '\n')
