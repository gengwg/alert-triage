#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
PORT=$(python3 - <<'PY'
import socket
s = socket.socket()
s.bind(('127.0.0.1', 0))
print(s.getsockname()[1])
s.close()
PY
)

cat > /tmp/triage_fakeserver.py <<'PY'
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlparse

now = int(time.time())
rules = {
    "status": "success",
    "data": {"groups": [{"rules": [{
        "name": "HighMemoryUsage",
        "type": "alerting",
        "query": "node_memory_utilization{instance=~\"node-.*\"}",
        "labels": {"severity": "warning"},
        "annotations": {"runbook_url": "https://example.com/runbooks/high-memory"}
    }]}]}}
alerts = {"status": "success", "data": {"result": [
    {"metric": {"instance": "node-01"}, "value": [0, "1"]},
    {"metric": {"instance": "node-04"}, "value": [0, "1"]},
    {"metric": {"instance": "node-07"}, "value": [0, "1"]}
]}}
state = {"status": "success", "data": {"result": [
    {"metric": {"instance": "node-01"}, "value": [now - 720, str(now - 720)]},
    {"metric": {"instance": "node-04"}, "value": [now - 240, str(now - 240)]},
    {"metric": {"instance": "node-07"}, "value": [now - 240, str(now - 240)]}
]}}
values = {"status": "success", "data": {"result": [
    {"metric": {"instance": "node-01"}, "value": [0, "87.4"]},
    {"metric": {"instance": "node-04"}, "value": [0, "91.2"]},
    {"metric": {"instance": "node-07"}, "value": [0, "88.0"]}
]}}

class H(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlparse(self.path)
        query = parse_qs(url.query).get('query', [''])[0]
        # Like Prometheus, match the alert name exactly.
        named = 'alertname="HighMemoryUsage"' in query
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        if url.path == '/api/v1/rules':
            self.wfile.write(json.dumps(rules).encode())
        elif query.startswith('ALERTS{') and named:
            self.wfile.write(json.dumps(alerts).encode())
        elif query.startswith('ALERTS_FOR_STATE{') and named:
            self.wfile.write(json.dumps(state).encode())
        elif query.startswith('node_memory_utilization'):
            self.wfile.write(json.dumps(values).encode())
        else:
            self.wfile.write(b'{"status":"success","data":{"result":[]}}')
    def log_message(self, *args):
        pass

HTTPServer(('127.0.0.1', int(sys.argv[1])), H).serve_forever()
PY

python3 /tmp/triage_fakeserver.py "$PORT" >/tmp/triage_fakeserver.log 2>&1 &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true; wait "$server_pid" 2>/dev/null || true' EXIT
for _ in {1..50}; do
  curl -s -o /dev/null "http://127.0.0.1:$PORT/" && break
  sleep 0.2
done

out=$(PROM_URL="http://127.0.0.1:$PORT" ./triage HighMemoryUsage)
printf '%s\n' "$out"

grep -q 'HighMemoryUsage  (warning)' <<<"$out"
grep -q 'runbook: https://example.com/runbooks/high-memory' <<<"$out"
grep -q 'node-01  87.4  for 12m' <<<"$out"
grep -q 'node-04  91.2  for 4m' <<<"$out"
grep -q 'node-07  88.0  for 4m' <<<"$out"

# The rule is found whatever the case, so the series must be too.
[[ $(PROM_URL="http://127.0.0.1:$PORT" ./triage highmemoryusage) == "$out" ]] || {
  echo 'FAIL: a name typed in another case hides the firing series' >&2; exit 1
}

echo 'triage test passed'
