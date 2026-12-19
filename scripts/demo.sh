#!/bin/bash
# Live demo of the 6 project scenarios.  Usage: scripts/demo.sh [1-6|all]
cd "$(dirname "$0")/.."; K=scripts/kx
SO="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=4 -o LogLevel=ERROR"
title() { printf '\n\e[1;36m%s\e[0m\n\e[2m%s\e[0m\n' "$1" "$2"; }
run()   { printf '\e[33m[%s]$ %s\e[0m\n' "$1" "$2"; $K "$1" "$2" 2>&1 | sed 's/^/    /'; }

s1() { title "1. Architecture overview" "Internet -> Edge -> IT FW -> (IPS) -> IT Core -> IT/IDMZ FW -> IDMZ -> OT FW -> (OT IPS) -> OT Core -> Cells"
  run pc   "ip -br addr show eth0; ip route | head -2"
  run pc   "traceroute -n -T -p 80 -w1 -q1 www.example.com"
  run wan  "curl -s -m4 http://198.51.100.2 | grep -o '<h1>.*</h1>'"; }
s2() { title "2. Industrial DMZ access" "Office PC -> Office OVS -> IT Core OVS -> IT/IDMZ Firewall -> Industrial DMZ OVS -> Jump Server"
  run pc   "traceroute -n -T -p 22 -w1 -q1 10.4.200.10"
  run pc   "sshpass -p 'Jump#2026' ssh $SO alice@10.4.200.10 'echo logged in to \$(hostname) as \$(whoami)'"
  run jump "sshpass -p 'Eng#2026' ssh $SO engineer@10.40.33.10 'echo \"now on \$(hostname), reading PLC A registers:\"; mbpoll -1 -q -t 4 -r 1 -c 6 10.40.31.10 | grep -F \"[\"'"
  run pc   "nc -zv -w3 10.40.10.10 80 || echo 'Office PC -> SCADA: BLOCKED (no direct IT->OT)'"; }
s3() { title "3. OT monitoring" "PLC A Simulator -> Production Cell A OVS -> OT Core OVS -> SCADA Server (Modbus/TCP 502)"
  run scada "traceroute -n -T -p 502 -w1 -q1 10.40.31.10"
  run scada "tail -n 4 /var/log/scada.log"
  run hmi1  "tail -n 2 /var/log/hmi.log"
  run hmi1  "nc -zv -w3 10.40.32.10 502 || echo 'HMI A -> PLC B: BLOCKED (cell isolation)'"; }
s4() { title "4. Historian transfer" "OT Historian -> OT Core OVS -> OT Suricata IPS -> OT Firewall -> Industrial DMZ OVS -> Historian Replica"
  run historian "traceroute -n -T -p 8080 -w1 -q1 10.4.200.20"
  run historian "tail -n 3 /var/log/historian.log"
  run erp  "curl -s -m4 http://10.4.200.20:8080/api/latest | python3 -m json.tool | head -20"
  run hist "nc -zv -w3 10.40.10.20 22 || echo 'Replica -> OT Historian: BLOCKED (push only, OT-initiated)'"
  run otips "grep -h 'Historian replication' /shared/logs/ot-ips/fast.log | tail -1"; }
s5() { title "5. NAC authenticator to RADIUS" "Office OVS -> IT Core OVS -> Management OVS -> FreeRADIUS (users in daloRADIUS DB)"
  run office "cat /var/log/nac.log; ovs-ofctl dump-flows br0 --no-stats | grep -E 'priority=1[05]0'"
  run office "eapol_test -c /etc/g4/eapol-ok.conf  -a 10.4.99.20 -s G4-NAC-Secret -A 10.4.99.11 -t 8 | tail -1"
  run office "eapol_test -c /etc/g4/eapol-bad.conf -a 10.4.99.20 -s G4-NAC-Secret -A 10.4.99.11 -t 8 | tail -1"
  run sql  "mariadb raddb -e 'select username,reply,authdate from radpostauth order by id desc limit 5'"
  echo "    Rogue device test: the Security Test PC logs off -> its switch port is closed"
  run test "wpa_cli -i eth0 logoff >/dev/null; sleep 2; ping -c1 -W2 10.4.15.1 >/dev/null && echo port OPEN || echo 'port CLOSED (unauthorized)'"
  run test "wpa_cli -i eth0 logon >/dev/null; for i in \$(seq 15); do ping -c1 -W1 10.4.15.1 >/dev/null && { echo 're-authenticated, port OPEN'; break; }; sleep 1; done"
  echo "    daloRADIUS web: http://localhost:8000  (administrator / radius)"; }
s6() { title "6. IT/OT boundary test" "Security Test PC -> Office OVS -> IT Core OVS -> IT/IDMZ Firewall -> Industrial DMZ OVS -> OT Firewall"
  run test "nmap -Pn -n -T4 --max-retries 0 -p 22,80,502,8080 10.4.200.2 10.40.10.10 10.40.31.10 | grep -E 'report|/tcp'"
  run itfw "grep 'IT->OT BLOCKED\\|SECTEST' /var/log/ulog/syslogemu.log | tail -3 | cut -c1-160"
  run itfw "iptables -nvL FORWARD | grep -E 'NFLOG|Chain' | head -6"
  echo "    Defense in depth (firewalls deliberately broken): scripts/fault-inject.sh"; }

case ${1:-all} in
  1|2|3|4|5|6) s$1 ;;
  all) for i in 1 2 3 4 5 6; do s$i; done ;;
  *) echo "usage: $0 [1-6|all]" ;;
esac
