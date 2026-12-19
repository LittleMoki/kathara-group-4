#!/bin/bash
# Defense-in-depth demo: simulate administrator mistakes ("permit any any") on the boundary firewalls
# and show that the next layers still protect the PLCs. Everything is restored at the end.
cd "$(dirname "$0")/.."; K=scripts/kx
attack() { $K test "nc -z -w3 10.40.31.10 502" >/dev/null 2>&1 && echo "  !!! Security Test PC REACHED PLC A Modbus/TCP" || echo "  -> attack Security Test PC -> PLC A :502 BLOCKED"; }
hits()   { $K "$1" "grep -c '$2' $3 2>/dev/null || true"; }
restore() { $K itfw "iptables -D FORWARD -j ACCEPT 2>/dev/null"; $K otfw "iptables -D FORWARD -j ACCEPT 2>/dev/null"; }
trap restore EXIT

echo "== Layer 0: normal operation"; attack
echo "   IT/IDMZ FW log entries 'IT->OT BLOCKED': $(hits itfw 'IT->OT BLOCKED' /var/log/ulog/syslogemu.log)"

echo; echo "== Fault 1: IT/IDMZ Firewall misconfigured with 'permit any any'"
$K itfw "iptables -I FORWARD 1 -j ACCEPT"
attack
echo "   -> stopped by the OT Firewall. Its log 'IT->OT BLOCKED': $(hits otfw 'G4-OTFW IT->OT BLOCKED' /var/log/ulog/syslogemu.log)"

echo; echo "== Fault 2: OT Firewall ALSO misconfigured with 'permit any any'"
$K otfw "iptables -I FORWARD 1 -j ACCEPT"
attack
echo "   -> stopped by the OT Suricata IPS (Modbus never crosses the boundary). Alerts:"
$K otips "grep 'Modbus/TCP across' /shared/logs/ot-ips/fast.log | tail -2"
echo "   (behind the IPS the OT Core ACL and the missing return route to IT are two more layers)"

echo; echo "== Restoring both firewalls"; restore; trap - EXIT
attack
