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

## Spinnaker releases (staging / prod)
UI: `kubectl -n spinnaker port-forward svc/spin-deck 9000` → application **devopspro**.

- **Canary failed:** the pipeline has already removed the canary and prod is untouched. Open the
  *Canary analysis* stage for the per-metric report, fix forward, and cut a new tag.
- **Prod rollout failed:** *Roll back prod* has undone the Deployment to the previous revision.
  Check `kubectl -n devopspro-prod rollout history deploy/devopspro`.
- **Roll back a healthy-looking bad release:** re-run `deploy-prod` and pick the previous version's
  execution ("Re-run" on that execution). Emergencies only: set `skipCanary=true`.
- **Pipelines look wrong in the UI:** they are managed in git (`deploy/platform/spinnaker/pipelines`),
  and UI edits are overwritten by the sync Job on the next Argo CD sync.
- **Sync Job failing:** `kubectl -n spinnaker logs job/spinnaker-pipeline-sync`. It is usually Gate
  not ready yet; the Job retries.

## Terraform (HCP Terraform)
- **Drift detected (staging/prod assessments):** open the workspace's Health tab, then either apply
  to converge or codify the manual change in git.
- **Stuck run / lock:** discard the run in the workspace UI, and never force-unlock during an apply.
