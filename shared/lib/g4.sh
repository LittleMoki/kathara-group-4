#!/bin/bash
# Group 4 lab - helper functions sourced by every <device>.startup file.

# Send all output of the startup script to a log file inside the device.
g4_log() { exec >>/var/log/g4-startup.log 2>&1; echo "===== $(date) startup of $(hostname)"; }

g4_forwarding() { sysctl -qw net.ipv4.ip_forward=1; sysctl -qw net.ipv4.conf.all.rp_filter=0; sysctl -qw net.ipv4.conf.default.rp_filter=0; }

# Start ulogd so that "-j NFLOG" rules are written to /var/log/ulog/syslogemu.log
# (iptables LOG does not work inside network namespaces, NFLOG does).
g4_ulogd() {
  mkdir -p /var/log/ulog
  sed -i 's#^logfile=.*#logfile="/var/log/ulog/ulogd.log"#' /etc/ulogd.conf
  ulogd -d
}

# Firewall skeleton: default deny on INPUT/FORWARD, stateful accept, drop INVALID.
g4_fw_init() {
  iptables -F; iptables -X; iptables -t nat -F
  iptables -P INPUT DROP; iptables -P FORWARD DROP; iptables -P OUTPUT ACCEPT
  iptables -A INPUT -i lo -j ACCEPT
  for c in INPUT FORWARD; do
    iptables -A $c -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
    iptables -A $c -m conntrack --ctstate INVALID -j DROP
  done
}

# g4_drop <chain> "<log prefix>" [iptables match...]  -> NFLOG (rate limited) + DROP
g4_drop() {
  local chain=$1 prefix=$2; shift 2
  iptables -A "$chain" "$@" -m limit --limit 30/min --limit-burst 20 -j NFLOG --nflog-group 0 --nflog-prefix "$prefix"
  iptables -A "$chain" "$@" -j DROP
}

# Open vSwitch with the kernel datapath, one bridge br0.
g4_ovs() {
  /usr/share/openvswitch/scripts/ovs-ctl --system-id=random start >/var/log/ovs-ctl.log 2>&1
  ovs-vsctl --may-exist add-br br0
  ip link set br0 up
}
# g4_access <port> <vlan>   |  g4_trunk <port> <vlan,vlan,...>  |  g4_svi <name> <vlan> <ip/prefix>
g4_access() { ip link set "$1" up; ovs-vsctl --may-exist add-port br0 "$1" tag="$2" vlan_mode=access; }
g4_trunk()  { ip link set "$1" up; ovs-vsctl --may-exist add-port br0 "$1" trunks="$2" vlan_mode=trunk; }
g4_svi() {
  ovs-vsctl --may-exist add-port br0 "$1" tag="$2" -- set interface "$1" type=internal
  ip addr add "$3" dev "$1"; ip link set "$1" up
}

# sshd with password login for the lab accounts
g4_sshd() {
  mkdir -p /run/sshd
  sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication yes/' /etc/ssh/sshd_config
  /usr/sbin/sshd
}
g4_user() { id "$1" >/dev/null 2>&1 || useradd -m -s /bin/bash "$1"; echo "$1:$2" | chpasswd; }

# Run a long-lived background program that survives the end of the startup script.
g4_bg() { local name=$1; shift; nohup setsid "$@" >>/var/log/$name.log 2>&1 < /dev/null & }

# Disable NIC offloads (needed for inline IPS and clean checksums on tap links).
g4_nooffload() { for i in "$@"; do ethtool -K "$i" gro off lro off tso off gso off rx off tx off >/dev/null 2>&1; done; }

# Use only our own default route on devices that also have a Kathara "bridged" (host access) interface.
g4_unbridge_default() { ip route del default 2>/dev/null; ip route add default via "$1"; }

g4_resolv() { printf 'search g4.lab\nnameserver %s\n' "$1" > /etc/resolv.conf; }
