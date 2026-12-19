# Group 4 — Manufacturing Enterprise Network (Kathará lab)

Networking Security, Enterprise Network Project. Instructor: Dr. Mansur Asranov.

This repository is a working Kathará emulation of the Group 4 topology: 33 devices, 32 links, and the 6 scenarios from the
project page. Addressing, VLANs, routing and security policy were designed by us, as the brief requires. Every service
is real: Open vSwitch switching, Linux routing, iptables firewalls, inline Suricata IPS, 802.1X with FreeRADIUS and
daloRADIUS, an EveBox console, and Modbus/TCP PLC simulators. The automated test suite checks **58 allow/block expectations**,
and all of them pass from a cold start.

---

## 1. What the network does

The network serves a manufacturing company with an office (IT) and a production plant (OT). It follows the
**Purdue model / IEC 62443 "zones and conduits"** approach:

* **Serial hierarchy.** The zones are chained one after another: Internet → IT → Industrial DMZ (IDMZ) → OT.
  The only way between zones is through a firewall, and every firewall denies by default.
* **No direct IT↔OT traffic.** Every connection from IT stops in the **Industrial DMZ**. People use the
  **Jump Server**. Data comes from the **Historian Replica**. OT pushes its data out, and nothing from IT or the IDMZ can open a session to a PLC.
* **One Internet uplink.** All Internet traffic goes through the Edge Router (NAT, anti-spoofing), the IT Firewall and
  the inline **IT Suricata IPS**. The public web server sits in its own **Public DMZ**.
* **Network Access Control.** An office port carries no traffic until the device passes **802.1X**. The Office OVS is
  the authenticator, it checks the device against FreeRADIUS, and FreeRADIUS reads the users from the daloRADIUS database.
* **Inspection and visibility.** Two inline IPS sensors (IT perimeter and OT boundary) block attacks and send every
  event to **EveBox**. Each firewall logs its drops with NFLOG.
* **Production keeps running.** SCADA and the HMIs poll the PLCs over Modbus/TCP. Production cells are isolated from each other, and
  only the engineering workstation may write to a PLC.

```
                                   Internet (wan)  203.0.113.0/24 public services
                                        │ 198.51.100.0/30  (single uplink)
                                  Edge Router  ── NAT / anti-spoofing
                                        │ 10.4.255.0/30
   Public Web ── Public DMZ OVS ── IT Firewall   (perimeter, default deny)
   172.16.4.10     VLAN 50              │ 10.4.255.4/30
                                 IT Suricata IPS  (inline, transparent)
                                        │
          ┌──────────────────────── IT Core OVS (L3: VLAN 10/15/20/99 SVIs, ACLs, DHCP relay) ─────────────┐
          │                             │                          │                                    │ 10.4.255.8/30
     Office OVS (802.1X)           ERP Server              Management OVS (VLAN 99)            IT / IDMZ Firewall
     │            │               10.4.20.10        FreeRADIUS  daloRADIUS DB  DNS/DHCP  EveBox        │ 10.4.200.0/24
 Office PC   Security Test PC                        .20         .21           .53       .60     Industrial DMZ OVS
 VLAN 10      VLAN 15 (.50)                                                                    │        │        │
 (DHCP)                                                                                   Jump .10  Replica .20  OT Firewall .2
                                                                                                                  │ 10.40.255.0/30
                                                                                                          OT Suricata IPS (inline)
                                                                                                                  │
                         ┌────────────── OT Core OVS (L3: VLAN 300/310/320/330 SVIs, zone ACLs) ──────────────┐
                    SCADA .10   OT Historian .20       Cell A OVS (310)      Cell B OVS (320)      Engineering OVS (330)
                    VLAN 300    VLAN 300               PLC A .10  HMI A .20  PLC B .10  HMI B .20  Engineer PC .10
```

## 2. Addressing and VLAN plan

Group 4 uses `10.4.0.0/16` for IT and the IDMZ, and `10.40.0.0/16` for OT. Public addresses come from the documentation ranges.

| Zone / segment | VLAN | Subnet | Gateway | Hosts |
|---|---|---|---|---|
| ISP link | – | 198.51.100.0/30 | – | wan .1, edge .2 (public IP of the company) |
| "Internet" services | – | 203.0.113.0/24 | – | www.example.com .10, public DNS .53 |
| Edge ↔ IT FW | – | 10.4.255.0/30 | – | edge .1, fw .2 |
| Public DMZ | 50 | 172.16.4.0/24 | IT FW .1 | Public Web .10 |
| IT FW ↔ IT Core (through the IPS) | – | 10.4.255.4/30 | – | fw .5, core .6 |
| IT Core ↔ IT/IDMZ FW | – | 10.4.255.8/30 | – | core .9, itfw .10 |
| Office | 10 | 10.4.10.0/24 | Core SVI .1 | Office PC (DHCP .100–.199) |
| Security test | 15 | 10.4.15.0/24 | Core SVI .1 | Security Test PC .50 |
| IT servers | 20 | 10.4.20.0/24 | Core SVI .1 | ERP .10 |
| Management | 99 | 10.4.99.0/24 | Core SVI .1 | Office OVS .11, Mgmt OVS .12, FreeRADIUS .20, daloRADIUS DB .21, DNS/DHCP .53, EveBox .60 |
| Industrial DMZ | 200 | 10.4.200.0/24 | itfw .1 / otfw .2 | Jump .10, Historian Replica .20 |
| OT FW ↔ OT Core (through the OT IPS) | – | 10.40.255.0/30 | – | otfw .1, otcore .2 |
| OT operations | 300 | 10.40.10.0/24 | OT Core SVI .1 | SCADA .10, OT Historian .20 |
| Production Cell A | 310 | 10.40.31.0/24 | OT Core SVI .1 | PLC A .10, HMI A .20 |
| Production Cell B | 320 | 10.40.32.0/24 | OT Core SVI .1 | PLC B .10, HMI B .20 |
| Engineering | 330 | 10.40.33.0/24 | OT Core SVI .1 | Engineer PC .10 |

**Switching.** Every switch is Open vSwitch with the kernel datapath. Access ports are tagged, and uplinks are 802.1Q trunks that carry only
the VLANs they need, for example `Office→Core = 10,15,99` and `Cell A→OT Core = 310`. The two core switches are **L3 switches**:
OVS internal ports act as SVIs, Linux routes between the VLANs, and iptables applies the inter-VLAN ACLs.

**Routing** is static. It is deterministic, and no dynamic routing protocol runs in OT. Summary routes are used:

| Device | Routes |
|---|---|
| Edge | default → ISP; 10.4.0.0/16 and 172.16.4.0/24 → IT FW |
| IT FW | default → Edge; 10.4.0.0/16 → IT Core |
| IT Core | default → IT FW; 10.4.200.0/24 and 10.40.0.0/16 → IT/IDMZ FW |
| IT/IDMZ FW | 10.4.0.0/16 → IT Core; 10.40.0.0/16 → OT FW (the policy never allows IT→OT) |
| OT FW | 10.40.0.0/16 → OT Core; **no default route**, so OT has no path to IT or the Internet |
| OT Core | default → OT FW |
| Jump / Replica | default → IT/IDMZ FW; 10.40.0.0/16 → OT FW |

These routes reproduce the paths drawn on the project page. `traceroute` from the Office PC to the Jump Server shows
`10.4.10.1 → 10.4.255.10 → 10.4.200.10`. The IPS sensors never show up in a traceroute because they are transparent bridges.

## 3. Security policy (default deny everywhere, stateful)

| Enforcement point | Allowed (everything else is dropped and logged with NFLOG) |
|---|---|
| **Edge Router** | DNAT 198.51.100.2:80/443 → Public Web; SNAT of the inside networks; anti-spoofing (RFC 1918 and bogon sources from the Internet are dropped); SSH to the router only from VLAN 99 |
| **IT Firewall** | Internet → Public Web 80/443 · IT → Internet 80/443/ICMP · DNS to the Internet **only** from 10.4.99.53 · Office → Public Web · VLAN 99 → DMZ/Edge SSH · DMZ → Internet 80/443/DNS · **DMZ → IT and Internet → IT: never** |
| **IT Core ACL** | Office → Internet/IDMZ (the next firewall decides), ERP 80/443, DNS · Security-test VLAN → boundaries only, no internal servers · ERP → Replica 8080 · VLAN 99 → anywhere · **Office → Management VLAN: blocked** |
| **IT/IDMZ Firewall** | Office → Jump SSH · ERP → Replica 8080 · VLAN 99 → IDMZ SSH/ICMP · IDMZ → DNS · **IT → OT (10.40/16): always dropped, first rule** · Security-test VLAN → IDMZ: dropped |
| **OT Firewall** | OT Historian → Replica 8080 (OT-initiated push) · Jump → Engineer PC SSH · Jump → SCADA web (read-only view) · **everything else IDMZ/IT → OT, and OT → anywhere: dropped** |
| **OT Core ACL** | SCADA and Historian → PLCs Modbus 502 · Engineer PC → PLCs 502, SCADA/Historian 22/80 · HMIs → SCADA web · **Cell A ↔ Cell B: dropped** |
| **IT Suricata IPS** | ET Open (~69,000 rules) in alert mode, plus local **drop** rules: EICAR malware test file, outbound Telnet/SMB, attack-tool user agents (sqlmap/nikto/nmap), directory traversal |
| **OT Suricata IPS** | Industrial protocols (Modbus 502, DNP3 20000, S7 102, EtherNet/IP 44818) crossing the boundary are **dropped** · SSH into OT from anything other than the Jump Server is dropped · replication allowed only as `POST /api/ingest` · audit alerts for remote engineering sessions and replication batches · ET Open ICS/SCADA rules |
| **NAC (Office OVS)** | Ports are closed (OpenFlow `drop`) and pass only EAPOL to the authenticator. After a RADIUS Access-Accept, a flow `in_port + source MAC → NORMAL` opens the port. It closes again on logoff |

## 4. The six project scenarios

| # | Scenario (path from the brief) | Function | Expected result in the lab |
|---|---|---|---|
| 1 | Architecture overview | Whole serial IT / IDMZ / OT hierarchy, single Internet uplink | All 33 devices start; Office PC reaches the Internet only through Core → IPS → IT FW → Edge (NAT); the public web is reachable from the Internet |
| 2 | **Industrial DMZ access**: Office PC → Office OVS → IT Core OVS → IT/IDMZ FW → IDMZ OVS → Jump Server | Remote access for staff without touching OT directly | `alice` SSHes to the Jump Server; from there **only** the Engineer PC (SSH) and the SCADA view are reachable. The Office PC itself cannot reach anything in OT |
| 3 | **OT monitoring**: PLC A → Cell A OVS → OT Core OVS → SCADA | Supervisory control and data acquisition | SCADA polls PLC A and PLC B over Modbus/TCP every 2 s, and the dashboard is at `http://10.40.10.10`. HMI A sees only PLC A, and Cell A ↔ Cell B is blocked |
| 4 | **Historian transfer**: OT Historian → OT Core → OT IPS → OT FW → IDMZ OVS → Historian Replica | Getting production data to the business without opening OT | The Historian **pushes** samples (POST /api/ingest) every 10 s. The ERP reads them from the Replica. The Replica can never connect into OT, and any other HTTP request leaving OT is dropped by the OT IPS |
| 5 | **NAC authenticator to RADIUS**: Office OVS → IT Core → Management OVS → FreeRADIUS | 802.1X port-based access control | The Office PC (`alice`) and Security Test PC (`sectest`) authenticate with PEAP/MSCHAPv2, and only then do their ports open and the PC gets DHCP. Wrong password or disabled user (`bob`) → Access-Reject. A device that logs off loses its port. Every attempt is stored in the DB and visible in daloRADIUS |
| 6 | **IT/OT boundary test**: Security Test PC → Office OVS → IT Core → IT/IDMZ FW → IDMZ OVS → OT Firewall | Proving that IT cannot reach OT | nmap, ping and Modbus probes from the test PC to the OT FW, SCADA and the PLCs are all *filtered*, and every attempt is logged by the IT/IDMZ FW. `scripts/fault-inject.sh` shows defense in depth: with the IT/IDMZ FW set to `permit any`, the OT FW still blocks. With both firewalls broken, the OT IPS drops the Modbus connection |

## 5. Running the lab

Requirements: Docker Desktop, Kathará 3.8+, and about 4 GB of free RAM. The bash scripts run from WSL or Git Bash.

```bash
cd /mnt/c/Users/<you>/Documents/Group4-Enterprise-Lab   # Windows: C:\Users\<you>\Documents\Group4-Enterprise-Lab
./build-images.sh          # once: builds g4/node, g4/ips, g4/dalodb on top of the course images
scripts/start.sh           # lclean + lstart + waits until every service is ready (~1.5 min)
tests/run-all.sh           # 58 checks, expected: "RESULT: 58 passed, 0 failed"
scripts/demo.sh all        # live demo of scenarios 1-6   (or: scripts/demo.sh 4)
scripts/fault-inject.sh    # defense-in-depth demonstration
scripts/kx pc bash         # shell on any device   (= kathara connect pc)
scripts/stop.sh            # kathara lclean
```

From PowerShell, `kathara lstart` and `kathara connect <device>` in the lab folder work as usual.

| Web console (on the host) | URL | Login |
|---|---|---|
| EveBox (alerts of both IPS) | http://localhost:5636 | no login |
| daloRADIUS (NAC users, auth log) | http://localhost:8000 | administrator / radius |

| Account | Where | Password |
|---|---|---|
| alice (802.1X + Jump Server SSH) | Office PC / Jump | `Alice#2026` (802.1X), `Jump#2026` (SSH) |
| sectest (802.1X) | Security Test PC | `SecTest#2026` |
| bob (disabled, Auth-Type Reject) | – | `Bob#2026` |
| engineer (SSH) | Engineer PC | `Eng#2026` |
| RADIUS shared secret | Office OVS ↔ FreeRADIUS | `G4-NAC-Secret` |

Useful logs inside the devices: `/var/log/g4-startup.log` (every device), `/var/log/ulog/syslogemu.log` (firewall
drops), `/var/log/nac.log` and `/var/log/hostapd.log` (office), `/var/log/freeradius/radius-debug.log` (radius),
`/var/log/scada.log`, `/var/log/hmi.log`, `/var/log/historian.log`, `/shared/logs/{it,ot}-ips/{eve.json,fast.log}`.

## 6. Repository layout

```
lab.conf                 33 devices, 32 collision domains (named <deviceA>_<deviceB>)
<device>.startup         addressing, VLANs, routes, firewall rules, services of that device
<device>/...             files copied into the device (Suricata yaml + rules, hostapd, FreeRADIUS, dnsmasq, ...)
shared/lib/g4.sh         helper functions used by all startup files (OVS, firewall, NFLOG, sshd ...)
shared/apps/             PLC simulator (Modbus/TCP server), SCADA/HMI poller, Historian, Replica, ERP sync
images/                  Dockerfiles: g4/node (FROM kathara/sdn-new), g4/ips (FROM suricata_kathara_generic),
                         g4/dalodb (FROM local/kathara-daloradius-web)
scripts/                 start, stop, wait-ready, demo, fault-inject, kx (exec helper)
tests/run-all.sh         automated policy verification
```

## 7. Design decisions and limitations

* **Inline, transparent IPS.** Suricata runs in AF_PACKET IPS mode (eth0 ⇄ eth1) and has no IP address. It fails closed:
  nothing passes until the engine has loaded its rules. The IT IPS inspects north–south traffic (IT ↔ Internet/DMZ). The OT IPS
  inspects every conduit crossing into or out of OT. East–west traffic inside OT is controlled by the OT Core ACLs.
* **Out-of-band log channel.** The sensors have no IP address, so they write EVE JSON to `/shared/logs`, the lab's
  shared folder. That folder plays the role of a dedicated out-of-band management network. EveBox reads both files.
* **daloRADIUS and EveBox web access** use a Kathará `bridged` interface for the host browser only. The startup script
  removes that interface's default route, so it is never a path into the lab.
* **The replication runs over plain HTTP on 8080** so the OT IPS can enforce the API at layer 7. In production we would use mutual TLS
  and terminate or inspect it on the conduit.
* **Logging.** iptables `LOG` does not work inside network namespaces, so firewalls use `NFLOG` with ulogd2, rate limited.
* **Static routing.** We chose it deliberately: it is small, deterministic, and keeps OT free of routing protocols. OSPF in IT would be the next step.
* The EICAR test file is assembled inside the "Internet" device at runtime, because Windows Defender deletes it from disk.
