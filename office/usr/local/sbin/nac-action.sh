#!/bin/bash
# hostapd_cli action script: opens / closes the switch port for a MAC after 802.1X success / logoff.
IF=$1 EV=$2 MAC=$3
case $IF in nac1) PORT=eth1 ;; nac2) PORT=eth2 ;; *) exit 0 ;; esac
case $EV in
  AP-STA-CONNECTED)
    ovs-ofctl add-flow br0 "priority=150,in_port=$PORT,dl_src=$MAC,actions=NORMAL"
    echo "$(date '+%F %T') AUTHORIZED   $MAC on $PORT (RADIUS Access-Accept)" >> /var/log/nac.log ;;
  AP-STA-DISCONNECTED)
    ovs-ofctl --strict del-flows br0 "priority=150,in_port=$PORT,dl_src=$MAC"
    echo "$(date '+%F %T') UNAUTHORIZED $MAC on $PORT" >> /var/log/nac.log ;;
esac
