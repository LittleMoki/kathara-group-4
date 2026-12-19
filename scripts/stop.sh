#!/bin/bash
cd "$(dirname "$0")/.."
KATHARA=${KATHARA:-kathara}; command -v $KATHARA >/dev/null 2>&1 || KATHARA="/mnt/c/Program Files/Kathara/kathara.exe"
"$KATHARA" lclean
