#!/bin/bash
# Waits until every service of the lab is up (IPS engines, 802.1X, DHCP, RADIUS, historian replication).
cd "$(dirname "$0")/.."; K=scripts/kx
probe() { $K "$1" "$2" >/dev/null 2>&1; }
declare -A checks=(
  ["IT IPS engine"]="ips|grep -q 'Engine started' /var/log/suricata.log"
  ["OT IPS engine"]="otips|grep -q 'Engine started' /var/log/suricata.log"
  ["802.1X Office PC + DHCP"]="pc|ip -4 addr show eth0 | grep -q 'inet 10.4.10.'"
  ["802.1X Security Test PC"]="test|ip -4 addr show eth0 | grep -q 10.4.15.50"
  ["FreeRADIUS"]="radius|grep -q 'Ready to process requests' /var/log/freeradius/radius-debug.log"
  ["daloRADIUS web"]="sql|curl -sf -m3 http://127.0.0.1:8000/ -o /dev/null"
  ["Historian -> Replica"]="historian|grep -q 'push .* 200' /var/log/historian.log"
  ["ERP sync"]="erp|grep -q synced /var/log/erp-sync.log"
  ["EveBox"]="eve|curl -sf -m3 http://127.0.0.1:5636/ -o /dev/null"
)
deadline=$((SECONDS+300))
for name in "${!checks[@]}"; do
  IFS='|' read -r dev cmd <<<"${checks[$name]}"
  until probe "$dev" "$cmd"; do
    [ $SECONDS -gt $deadline ] && { echo "  NOT READY: $name"; continue 2; }
    sleep 3
  done
  echo "  ready: $name"
done
