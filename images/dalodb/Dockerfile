# g4/dalodb - daloRADIUS web UI (course image local/kathara-daloradius-web, Debian 13)
# + local MariaDB server holding the FreeRADIUS/daloRADIUS schema ("daloRADIUS DB" node).
FROM local/kathara-daloradius-web
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
      mariadb-server iproute2 iputils-ping procps tcpdump iptables curl netcat-openbsd \
 && rm -rf /var/lib/apt/lists/*
ENTRYPOINT []
CMD ["/bin/bash"]
