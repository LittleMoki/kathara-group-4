#!/bin/bash
# Group 4 - automated verification of addressing, routing, VLANs, NAC and security policy.
# Every line is one expectation: ALLOW = must succeed, BLOCK = must fail. Usage: tests/run-all.sh
cd "$(dirname "$0")/.."; K=scripts/kx
pass=0; fail=0; failed=()
check() { # check ALLOW|BLOCK "<description>" <device> "<command>"
  local exp=$1 desc=$2 dev=$3 cmd=$4 rc
  $K "$dev" "$cmd" >/dev/null 2>&1; rc=$?
  if { [ $exp = ALLOW ] && [ $rc -eq 0 ]; } || { [ $exp = BLOCK ] && [ $rc -ne 0 ]; }; then
    printf '  \e[32mPASS\e[0m  %-5s %-8s %s\n' "$exp" "$dev" "$desc"; pass=$((pass+1))
  else
    printf '  \e[31mFAIL\e[0m  %-5s %-8s %s\n' "$exp" "$dev" "$desc"; fail=$((fail+1)); failed+=("$dev: $desc")
  fi
}
section() { printf '\n\e[1m%s\e[0m\n' "$1"; }
SSH="sshpass -p"; SO="-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=4 -o LogLevel=ERROR"

section "1. Perimeter: Internet, Edge NAT, IT Firewall, Public DMZ"
check ALLOW "Internet -> public web http://198.51.100.2 (DNAT to DMZ)"   wan "curl -sf -m4 http://198.51.100.2 | grep -q 'Group 4 Manufacturing'"
check ALLOW "Internet -> public web https://198.51.100.2"                wan "curl -skf -m4 https://198.51.100.2 | grep -q 'Group 4'"
check BLOCK "Internet -> ERP 10.4.20.10 (attacker adds a route)"         wan "ip route replace 10.4.0.0/16 via 198.51.100.2; curl -sf -m3 http://10.4.20.10; rc=\$?; ip route del 10.4.0.0/16; exit \$rc"
check BLOCK "Internet -> Edge SSH"                                       wan "nc -z -w3 198.51.100.2 22"
check ALLOW "Management VLAN -> Edge / IT FW SSH (admin access)"         dns "nc -z -w3 10.4.255.1 22 && nc -z -w3 10.4.255.5 22"
check BLOCK "Office PC -> IT FW SSH (admin only from VLAN 99)"           pc  "nc -z -w3 10.4.255.5 22"
check BLOCK "Public DMZ web -> ERP (DMZ may not enter IT)"               web "curl -sf -m3 http://10.4.20.10"
check ALLOW "Public DMZ web -> Internet updates"                         web "curl -sf -m4 http://203.0.113.10"
check ALLOW "Office PC -> Internet http://www.example.com (DNS+NAT+IPS)" pc  "curl -sf -m5 http://www.example.com | grep -q example"
check ALLOW "Office PC -> public web in DMZ"                             pc  "curl -sf -m4 http://172.16.4.10 | grep -q 'Group 4'"
check BLOCK "Office PC -> Internet DNS directly (only internal resolver)" pc "dig +time=2 +tries=1 @203.0.113.53 www.example.com | grep -q 'ANSWER: 1'"
check BLOCK "Office PC -> EICAR download (IT Suricata IPS drop)"         pc  "curl -sf -m5 http://203.0.113.10/eicar.com"
check ALLOW "Internet host really listens on Telnet/SMB (control check)" wan "nc -z -w2 203.0.113.10 23 && nc -z -w2 203.0.113.10 445"
check BLOCK "Office PC -> outbound Telnet"                               pc  "nc -z -w3 203.0.113.10 23"
check BLOCK "Office PC -> outbound SMB"                                  pc  "nc -z -w3 203.0.113.10 445"
check BLOCK "Office PC -> web with sqlmap user-agent (IPS drop)"         pc  "curl -sf -m5 -A sqlmap/1.7 http://www.example.com"

section "2. IT internal: VLANs, DHCP, DNS, inter-VLAN ACLs"
check ALLOW "Office PC got DHCP lease in VLAN 10"                        pc  "ip -4 addr show eth0 | grep -q 'inet 10.4.10.1[0-9][0-9]/24'"
check ALLOW "Office PC resolves erp.g4.lab via 10.4.99.53"               pc  "getent hosts erp.g4.lab | grep -q 10.4.20.10"
check ALLOW "Office PC -> ERP intranet with live production data"       pc  "curl -sf -m4 http://erp.g4.lab | grep -q PLC-A"
check BLOCK "Office PC -> management VLAN (RADIUS server)"               pc  "ping -c1 -W2 10.4.99.20"
check BLOCK "Office PC -> daloRADIUS web"                                pc  "nc -z -w3 10.4.99.21 8000"
check BLOCK "Security Test PC -> ERP server"                             test "nc -z -w3 10.4.20.10 80"
check ALLOW "Mgmt (DNS server) -> Internet name resolution"              dns "dig +time=2 +tries=1 @10.4.99.53 www.example.com | grep -q 203.0.113.10"

section "3. Scenario 2 - Industrial DMZ access (Office PC -> Jump Server)"
check ALLOW "Office PC -> Jump Server SSH (alice)"                    pc  "$SSH 'Jump#2026' ssh $SO alice@10.4.200.10 hostname"
check BLOCK "Office PC -> Historian Replica (only ERP may read it)"      pc  "nc -z -w3 10.4.200.20 8080"
check BLOCK "Office PC -> SCADA in OT"                                   pc  "nc -z -w3 10.40.10.10 80"
check ALLOW "Jump -> Engineer PC SSH (the only remote path into OT)"     jump "$SSH 'Eng#2026' ssh $SO engineer@10.40.33.10 hostname"
check ALLOW "Jump -> SCADA dashboard (read-only view)"                   jump "curl -sf -m4 http://10.40.10.10 | grep -q SCADA"
check BLOCK "Jump -> PLC A Modbus/TCP 502"                               jump "nc -z -w3 10.40.31.10 502"
check BLOCK "Jump -> Internet"                                           jump "curl -sf -m3 http://203.0.113.10"

section "4. Scenario 3 - OT monitoring (PLC -> Cell OVS -> OT Core -> SCADA)"
check ALLOW "SCADA reads PLC A over Modbus/TCP"                          scada "tail -n 6 /var/log/scada.log | grep -q 'PLC-A OK'"
check ALLOW "SCADA reads PLC B over Modbus/TCP"                          scada "tail -n 6 /var/log/scada.log | grep -q 'PLC-B OK'"
check ALLOW "HMI A reads PLC A (same cell, layer 2)"                     hmi1 "tail -n 3 /var/log/hmi.log | grep -q 'PLC-A OK'"
check ALLOW "Engineer PC reads PLC A registers (mbpoll)"                 engpc "mbpoll -1 -q -t 4 -r 1 -c 6 10.40.31.10 | grep -q '\[6\]'"
check BLOCK "HMI A -> PLC B (Cell A <-> Cell B isolation)"               hmi1 "nc -z -w3 10.40.32.10 502"
check BLOCK "PLC B -> PLC A (Cell B <-> Cell A isolation)"               plc2 "ping -c1 -W2 10.40.31.10"
check BLOCK "PLC A -> Internet / IDMZ"                                   plc1 "nc -z -w3 10.4.200.20 8080"

section "5. Scenario 4 - Historian transfer (OT Historian -> IDMZ Replica -> ERP)"
check ALLOW "OT Historian pushed samples to the Replica (HTTP 200)"      historian "grep -q 'push .* 200' /var/log/historian.log"
check ALLOW "ERP reads the Replica /api/latest"                          erp "curl -sf -m4 http://10.4.200.20:8080/api/latest | grep -q PLC-B"
check BLOCK "Replica -> OT Historian (IDMZ may not initiate into OT)"    hist "nc -z -w3 10.40.10.20 22"
check BLOCK "OT Historian -> Replica GET / (OT IPS: only POST /api/ingest)" historian "curl -sf -m4 http://10.4.200.20:8080/"
check BLOCK "OT Historian -> Internet"                                   historian "curl -sf -m3 http://203.0.113.10"

section "6. Scenario 5 - NAC: Office OVS authenticator -> FreeRADIUS (-> daloRADIUS DB)"
check ALLOW "802.1X alice (PEAP/MSCHAPv2) -> Access-Accept"              office "eapol_test -c /etc/g4/eapol-ok.conf -a 10.4.99.20 -s G4-NAC-Secret -A 10.4.99.11 -t 8 | grep -q '^SUCCESS'"
check BLOCK "802.1X alice wrong password -> Access-Reject"               office "eapol_test -c /etc/g4/eapol-bad.conf -a 10.4.99.20 -s G4-NAC-Secret -A 10.4.99.11 -t 8 | grep -q '^SUCCESS'"
check BLOCK "802.1X disabled user bob -> Access-Reject"                  office "eapol_test -c /etc/g4/eapol-bob.conf -a 10.4.99.20 -s G4-NAC-Secret -A 10.4.99.11 -t 8 | grep -q '^SUCCESS'"
check BLOCK "RADIUS with a wrong shared secret is ignored"               office "eapol_test -c /etc/g4/eapol-ok.conf -a 10.4.99.20 -s wrong -A 10.4.99.11 -t 4 | grep -q '^SUCCESS'"
check ALLOW "Office PC port authorized (supplicant AUTHENTICATED)"       pc  "wpa_cli -i eth0 status | grep -q 'suppPortStatus=Authorized'"
check ALLOW "Accepted logins recorded in the daloRADIUS DB"              sql "mariadb raddb -N -e \"select count(*) from radpostauth where username='alice' and reply='Access-Accept'\" | grep -qv '^0$'"
check ALLOW "daloRADIUS operator UI is up"                               sql "curl -sf -m4 http://127.0.0.1:8000/ -o /dev/null"

section "7. Scenario 6 - IT/OT boundary test (Security Test PC)"
check ALLOW "Security Test PC passed 802.1X and is online"               test "ping -c1 -W2 10.4.15.1"
check BLOCK "Test PC -> SCADA (ping)"                                    test "ping -c1 -W2 10.40.10.10"
check BLOCK "Test PC -> PLC A Modbus/TCP 502"                            test "nc -z -w3 10.40.31.10 502"
check BLOCK "Test PC -> OT Firewall IDMZ address"                        test "ping -c1 -W2 10.4.200.2"
check BLOCK "Test PC -> Jump Server SSH"                                 test "nc -z -w3 10.4.200.10 22"
check ALLOW "IT/IDMZ FW logged the IT->OT attempts"                      itfw "grep -q 'G4-ITFW IT->OT BLOCKED' /var/log/ulog/syslogemu.log"

section "8. Monitoring - Suricata -> EveBox"
check ALLOW "IT IPS recorded the EICAR drop (eve.json)"                  eve "grep -q 'EICAR' /shared/logs/it-ips/eve.json"
check ALLOW "OT IPS audited historian replication"                       eve "grep -q 'Historian replication batch' /shared/logs/ot-ips/eve.json"
check ALLOW "EveBox web console answers on :5636"                        eve "curl -sf -m4 http://127.0.0.1:5636/ -o /dev/null"

printf '\n\e[1mRESULT: %d passed, %d failed\e[0m\n' $pass $fail
for f in "${failed[@]}"; do echo "  failed: $f"; done
[ $fail -eq 0 ]
