#!/bin/bash
# ERP: every 10 s pull production data from the Historian Replica in the IDMZ (read-only)
# and publish it on the ERP intranet page.
while true; do
  if curl -s -m 4 http://10.4.200.20:8080/api/latest -o /tmp/latest.json; then
    cp /tmp/latest.json /var/www/html/production.json
    python3 - <<'PY'
import json, html
d = json.load(open("/var/www/html/production.json"))
rows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % (p, v["units"], v["status"], v["ts"]) for p, v in d["plcs"].items())
open("/var/www/html/index.html", "w").write(
  "<html><head><meta http-equiv='refresh' content='10'></head><body><h2>Group 4 ERP - production overview</h2>"
  "<p>source: Historian Replica (IDMZ), updated %s, samples %s</p><table border=1><tr><th>Line</th><th>Units produced</th>"
  "<th>Status</th><th>Last sample</th></tr>%s</table></body></html>" % (d["updated"], d["total_samples"], rows))
PY
    echo "$(date +%T) synced from replica"
  else
    echo "$(date +%T) replica unreachable"
  fi
  sleep 10
done
