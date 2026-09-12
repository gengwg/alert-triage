# alert-triage

A bash script `triage` that takes an alert name and prints its runbook link
plus the currently firing series. Uses curl and jq against a Prometheus
server at `$PROM_URL`.

## Target output

```
HighMemoryUsage  (warning)
runbook: https://example.com/runbooks/high-memory
firing (3):
  node-01  87.4  for 12m
  node-04  91.2  for 4m
  node-07  88.0  for 4m
```

## Behavior

1. `GET $PROM_URL/api/v1/rules` — find the alerting rule whose name matches
   the argument case-insensitively. Print its name, `labels.severity`, and
   `annotations.runbook_url`. Note the response nests rules under
   `data.groups[].rules[]`. If nothing matches, print the closest names as
   suggestions and exit 1.
2. `GET $PROM_URL/api/v1/query` with `ALERTS{alertname="<name>",alertstate="firing"}`
   — one line per series: instance label, value, and how long it has been
   firing (from `ALERTS_FOR_STATE` where available).
3. Print `no firing series` when the result is empty.

## Constraints

- `set -euo pipefail`.
- Quote the alert name where it is interpolated into the PromQL query.
- Clear errors for a missing `$PROM_URL`, a non-200 response, and a missing jq.
- Under 80 lines.
- Use example.com and generic hostnames in docs and tests.
