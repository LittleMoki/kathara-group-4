#!/bin/bash
# 802.1X client logic shared by Office PC and Security Test PC.
# Starts wpa_supplicant, waits for "Authorized", retries (RADIUS may still be booting), then runs $1 (network setup).
ip link set eth0 up
wpa_supplicant -B -D wired -i eth0 -c /etc/wpa_supplicant/g4-8021x.conf -f /var/log/wpa_supplicant.log
for i in $(seq 1 90); do
  if wpa_cli -i eth0 status 2>/dev/null | grep -q 'suppPortStatus=Authorized'; then
    echo "$(date) 802.1X: port authorized"; break
  fi
  # restart the EAP exchange every 20 s while not authorized
  [ $((i % 10)) -eq 0 ] && { wpa_cli -i eth0 logoff >/dev/null; sleep 1; wpa_cli -i eth0 logon >/dev/null; }
  sleep 2
done
eval "$1"
