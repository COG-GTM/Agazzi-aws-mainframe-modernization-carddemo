#!/usr/bin/env python3
"""Harness-only rewrite of a CardDemo CICS online program for GnuCOBOL. Never applied to app/.

usage: cicspre.py IN.cbl OUT.cbl MAP-FIELD...

* EIB (EIBCALEN, EIBAID) and the LINKAGE DFHCOMMAREA move into WORKING-STORAGE; a prologue loads
  CARDDEMO-COMMAREA from $CICS_COMMAREA and EIBAID from $CICS_EIBAID.
* EXEC CICS READ / REWRITE become calls to cicsstub.c; SEND, XCTL and RETURN become DISPLAY lines
  (SEND|<WS-MESSAGE>, XCTL|<program>[|<commarea>], RETURN|) and XCTL / RETURN end the run.
* EXEC CICS RECEIVE fills each MAP-FIELD of the INTO map from $MAP_<field>.
* DFHRESP(name) becomes the numeric CICS response code.
"""
import re
import sys

RESP = {'NORMAL': 0, 'NOTFND': 13, 'DUPREC': 14, 'DUPKEY': 15, 'ENDFILE': 20, 'MAPFAIL': 36}
IND = ' ' * 11


def arg(text, name):
    m = re.search(name + r'\s*\(\s*([^()]+?(?:\([^()]*\))?)\s*\)', text)
    return m.group(1) if m else None


def translate(text, map_fields):
    cmd = re.search(r'EXEC\s+CICS\s+(\w+)', text).group(1)
    resp, resp2 = arg(text, 'RESP'), arg(text, 'RESP2')
    out = []
    if cmd == 'READ':
        out += ['MOVE LENGTH OF ' + arg(text, 'RIDFLD') + ' TO HARNESS-KEYLEN',
                'MOVE LENGTH OF ' + arg(text, 'INTO') + ' TO HARNESS-RECLEN',
                "CALL 'CICSREAD' USING " + arg(text, 'DATASET') + ' ' + arg(text, 'RIDFLD'),
                '     ' + arg(text, 'INTO'),
                '     BY VALUE HARNESS-KEYLEN HARNESS-RECLEN',
                'END-CALL']
    elif cmd == 'REWRITE':
        out += ['MOVE LENGTH OF ' + arg(text, 'FROM') + ' TO HARNESS-RECLEN',
                "CALL 'CICSRWRT' USING " + arg(text, 'DATASET') + ' ' + arg(text, 'FROM'),
                '     BY VALUE HARNESS-RECLEN',
                'END-CALL']
    elif cmd == 'RECEIVE':
        into = arg(text, 'INTO')
        for f in map_fields:
            out.append(f"ACCEPT {f} OF {into} FROM ENVIRONMENT 'MAP_{f}'")
        out.append('MOVE 0 TO RETURN-CODE')
    elif cmd == 'SEND':
        out += ["DISPLAY 'SEND|' WS-MESSAGE", 'MOVE 0 TO RETURN-CODE']
    elif cmd == 'XCTL':
        commarea = arg(text, 'COMMAREA')
        shown = " '|' " + commarea if commarea else ''
        out += ["DISPLAY 'XCTL|' " + arg(text, 'PROGRAM') + shown, 'GOBACK']
    elif cmd == 'RETURN':
        out += ["DISPLAY 'RETURN|'", 'GOBACK']
    else:
        sys.exit(f'cicspre: unsupported EXEC CICS {cmd}')
    if resp:
        out.append('MOVE RETURN-CODE TO ' + resp)
    if resp2:
        out.append('MOVE 0 TO ' + resp2)
    return out


def main():
    src = open(sys.argv[1], encoding='latin-1').read().splitlines()
    map_fields = sys.argv[3:]
    out, i = [], 0
    while i < len(src):
        line = src[i]
        code = line[6:72] if len(line) > 6 else ''
        comment = code[:1] in ('*', '/')
        if comment:
            out.append(line)
        elif re.search(r'\bWORKING-STORAGE\s+SECTION', code):
            out += [line,
                    '       01 DFHEIBLK.',
                    '          05 EIBCALEN PIC S9(4) COMP.',
                    '          05 EIBAID   PIC X(01).',
                    '       01 HARNESS-KEYLEN PIC S9(9) COMP-5.',
                    '       01 HARNESS-RECLEN PIC S9(9) COMP-5.']
        elif re.search(r'\bLINKAGE\s+SECTION', code):
            pass
        elif re.search(r'\bPROCEDURE\s+DIVISION\s*\.', code):
            out += [line,
                    IND + "ACCEPT CARDDEMO-COMMAREA FROM ENVIRONMENT 'CICS_COMMAREA'",
                    IND + "ACCEPT EIBAID FROM ENVIRONMENT 'CICS_EIBAID'",
                    IND + 'MOVE LENGTH OF CARDDEMO-COMMAREA TO EIBCALEN',
                    IND + 'MOVE CARDDEMO-COMMAREA TO DFHCOMMAREA(1:EIBCALEN)',
                    IND + 'INITIALIZE CARDDEMO-COMMAREA.']
        elif re.search(r'\bEXEC\s+CICS\b', code):
            block = []
            while True:
                block.append(src[i][6:72])
                if 'END-EXEC' in src[i][6:72]:
                    break
                i += 1
            stmts = translate(' '.join(block), map_fields)
            if block[-1].rstrip().endswith('.'):
                stmts[-1] += '.'
            out += [IND + s for s in stmts]
        else:
            def resp(m):
                if m.group(1) not in RESP:
                    sys.exit(f'cicspre: unknown DFHRESP({m.group(1)})')
                return str(RESP[m.group(1)])
            out.append(re.sub(r'DFHRESP\(\s*(\w+)\s*\)', resp, line))
        i += 1
    open(sys.argv[2], 'w', encoding='latin-1').write('\n'.join(out) + '\n')


main()
