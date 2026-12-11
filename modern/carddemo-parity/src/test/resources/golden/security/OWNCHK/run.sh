#!/usr/bin/env bash
# security OWNCHK regression: object-level authorization of the account/card programs.
# 1. Wiring: COACTVWC, COACTUPC, COCRDLIC, COCRDUPC copy CSOWNWSY/CSOWNPDY and PERFORM
#    9900-CHECK-OWNERSHIP before any file I/O in the paragraphs that read/rewrite account or card
#    data (and as a record filter in COCRDLIC 9500-FILTER-RECORDS); the four programs still pass a
#    GnuCOBOL syntax check with EXEC CICS blanked out.
# 2. Behaviour: the original CSOWNPDY paragraph runs under GnuCOBOL against the DUSRSECJ seed users
#    and app/data/ASCII/cardxref.txt for every case of input/SCENARIOS.txt.
# expected/OWNCHK.txt is the hand-written specification. Usage: run.sh [--verify]
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../../../../../../../.." && pwd)"
WORK="$REPO/modern/carddemo-parity/target/golden-work/OWNCHK"
command -v cobc >/dev/null || { sudo apt-get update -qq && sudo apt-get install -y -qq gnucobol; }
rm -rf "$WORK" && mkdir -p "$WORK"
python3 "$HERE/build.py" "$WORK"
for pgm in COACTVWC COACTUPC COCRDLIC COCRDUPC; do
  python3 - "$REPO/app/cbl/$pgm.cbl" "$WORK/syntax/$pgm.cbl" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
s = re.sub(r"EXEC\s+CICS.*?END-EXEC", "CONTINUE", s, flags=re.S)
s = re.sub(r"DFHRESP\(\w+\)", "0", s)
s = re.sub(r"(WORKING-STORAGE SECTION\.[^\n]*\n)",
           r"\1       01 EIBCALEN PIC S9(4) COMP.\n       01 EIBAID PIC X.\n", s, count=1)
open(sys.argv[2], "w").write(s)
PY
  cobc -fsyntax-only -std=ibm -w -I "$WORK/syntax" -I "$HERE/stubs" -I "$REPO/app/cpy-bms" \
    "$WORK/syntax/$pgm.cbl"
done
cobc -x -std=ibm -I "$WORK/cpy" -I "$REPO/app/cpy" -o "$WORK/owndrv" \
  "$HERE/OWNDRV.cbl" "$HERE/stubs/CICSREAD.cbl"
cp "$HERE/input/SCENARIOS.txt" "$WORK/SCENARIOS.txt"
(cd "$WORK" && LC_ALL=C ./owndrv)
cat "$WORK/WIRING.txt" > "$WORK/OWNCHK.txt"
sed -e 's/ *$//' "$WORK/OWNCHK.out" >> "$WORK/OWNCHK.txt"
if [ "${1:-}" = "--verify" ]; then
  diff -u "$HERE/expected/OWNCHK.txt" "$WORK/OWNCHK.txt"
  echo "[golden] OWNCHK: zero diff"
else
  cp "$WORK/OWNCHK.txt" "$HERE/expected/OWNCHK.txt"
  echo "[golden] OWNCHK: expected/OWNCHK.txt written"
fi
