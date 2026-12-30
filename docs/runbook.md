# DevOpsPro Runbook

Dashboards: Grafana -> *DevOpsPro / Golden Signals*. Logs are JSON on stdout (filter by `request_id`).

## ErrorBudgetFastBurn
5xx ratio is >14.4x the SLO budget rate over both 5m and 1h windows.
1. Check if a deploy just happened: `kubectl -n devopspro-prod rollout history deploy/devopspro` and Argo CD history.
2. If yes, **roll back first, investigate later**: revert the promotion commit in `deploy/environments/prod/values.yaml` (git revert + merge). Argo CD syncs the previous digest.
   Emergency only: `argocd app rollback devopspro-prod`, then reconcile git.
3. If not deploy-related, inspect logs: `kubectl -n devopspro-prod logs -l app.kubernetes.io/name=devopspro --since=15m | jq 'select(.status>=500)'`.

## HighLatencyP95
1. Check saturation panel and HPA: `kubectl -n devopspro-prod get hpa`.
2. If HPA is at `maxReplicas`, raise it in prod values via PR; check node capacity (`kubectl top nodes`).
3. Check for CPU throttling / OOMKills: `kubectl -n devopspro-prod get events --sort-by=.lastTimestamp`.

## ServiceDown
1. `kubectl -n devopspro-prod get pods` - look for CrashLoopBackOff / ImagePullBackOff.
2. `kubectl -n devopspro-prod describe pod <pod>` for probe failures and events.
3. ImagePullBackOff: verify the digest exists in GHCR and the release workflow succeeded.

## Postmortems
Blameless, within 5 business days, for every page-severity incident. Track action items as issues labelled `postmortem`.
