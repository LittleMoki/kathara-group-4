# g4/ips - Suricata 7 + EveBox (course image suricata_kathara_generic, Debian 13) with ET Open rules baked in.
FROM suricata_kathara_generic
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends suricata-update curl iptables netcat-openbsd \
 && rm -rf /var/lib/apt/lists/* \
 && (suricata-update --no-test || true) && ls -la /var/lib/suricata/rules/ || true
CMD ["/bin/bash"]
