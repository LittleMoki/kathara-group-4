# g4/node - one image for every Debian device of the lab (routers, firewalls, OVS switches, servers, PCs).
# Built on top of the course image kathara/sdn-new (Debian 12 + Open vSwitch + hostapd).
FROM kathara/sdn-new
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      wpasupplicant eapoltest freeradius freeradius-mysql freeradius-utils mariadb-client \
      isc-dhcp-relay isc-dhcp-client dnsmasq apache2 openssl mbpoll nmap conntrack ulogd2 \
      openssh-server sshpass procps psmisc netcat-openbsd \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /var/log/ulog /run/sshd \
 && cd /etc/freeradius/3.0/certs && bash ./bootstrap >/tmp/certs.log 2>&1 && chown -R freerad:freerad . && ls *.pem
CMD ["/bin/bash"]
