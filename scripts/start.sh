#!/bin/bash
# Start the whole lab from scratch and wait until it is ready. Usage: scripts/start.sh
cd "$(dirname "$0")/.."
KATHARA=${KATHARA:-kathara}; command -v $KATHARA >/dev/null 2>&1 || KATHARA="/mnt/c/Program Files/Kathara/kathara.exe"
"$KATHARA" lclean >/dev/null 2>&1
rm -rf shared/logs/it-ips shared/logs/ot-ips; mkdir -p shared/logs
"$KATHARA" lstart --noterminals
echo "Waiting for services..."; scripts/wait-ready.sh
