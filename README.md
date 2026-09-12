# alert-triage

Print an alert's runbook link and its currently firing series.

```
$ export PROM_URL=https://prometheus.example.com
$ triage HighMemoryUsage
HighMemoryUsage  (warning)
runbook: https://example.com/runbooks/high-memory
firing (3):
  node-01  87.4  for 12m
  node-04  91.2  for 4m
  node-07  88.0  for 4m
```

Needs bash, curl and jq. Tests: `./tests/test_triage.sh`.

Written with GitHub Copilot CLI.
