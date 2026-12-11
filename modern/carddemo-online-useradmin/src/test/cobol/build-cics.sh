#!/usr/bin/env bash
# Builds an original CardDemo CICS program from app/cbl for the GnuCOBOL harness (cicspre.py +
# cicsstub.c). usage: build-cics.sh PROGRAM WORKDIR MAP-FIELD...  -> WORKDIR/PROGRAM
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../../../../.." && pwd)"
PGM="$1"; WORK="$2"; shift 2
mkdir -p "$WORK"
python3 "$HERE/cicspre.py" "$REPO/app/cbl/$PGM.cbl" "$WORK/$PGM.cbl" "$@"
cobc -x -std=ibm -I "$HERE/cpy" -I "$REPO/app/cpy" -I "$REPO/app/cpy-bms" \
  -o "$WORK/$PGM" "$WORK/$PGM.cbl" "$HERE/cicsstub.c"
