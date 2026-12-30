# DevOpsPro Runbook

Dashboards: Grafana -> *DevOpsPro / Golden Signals* (local stack). Logs are JSON on stdout (filter by `request_id`).

Cluster access: `aws ssm start-session --target <instance_id>` (output of `devopspro-cluster`), then
`sudo -i` and use `kubectl` (k3s puts it on the PATH). Prod runs as an Argo Rollout:
`kubectl argo rollouts` needs the plugin, or use `kubectl -n devopspro-prod get rollout,analysisrun`.

## ErrorBudgetFastBurn
5xx ratio is >14.4x the SLO budget rate over both 5m and 1h windows.
1. Check if a deploy just happened: `kubectl -n devopspro-prod get rollout devopspro -o wide` and `git log deploy/environments/prod`.
2. If yes, **roll back first, investigate later**: revert the promotion commit in `deploy/environments/prod/values.yaml` (git revert + merge). Argo CD syncs the previous digest.
   Mid-canary: `kubectl argo rollouts abort devopspro -n devopspro-prod` returns all traffic to stable.
3. If not deploy-related, inspect logs: `kubectl -n devopspro-prod logs -l app.kubernetes.io/name=devopspro --since=15m | jq 'select(.status>=500)'`.

## HighLatencyP95
1. Check saturation and node capacity: `kubectl top pods -A`, `kubectl top nodes`. Everything shares one 2 GB node.
2. If the node is full, lower other environments' replicas or raise `instance_type` to another Free Tier type (`m7i-flex.large`, 8 GB, costs ~4x the credits).
3. Check for CPU throttling / OOMKills: `kubectl -n devopspro-prod get events --sort-by=.lastTimestamp`.

## ServiceDown
1. `kubectl -n devopspro-prod get pods` - look for CrashLoopBackOff / ImagePullBackOff.
2. `kubectl -n devopspro-prod describe pod <pod>` for probe failures and events.
3. ImagePullBackOff: verify the digest exists in GHCR and the release workflow succeeded.

## Postmortems
Blameless, within 5 business days, for every page-severity incident. Track action items as issues labelled `postmortem`.

## Releases (staging / prod)
- **Approve prod:** open the Release run for the tag, check staging, then *Review deployments* → `prod`.
- **Canary failed:** the AnalysisRun failed, so Argo Rollouts aborted and scaled stable back up; prod
  serves the old version. See `kubectl -n devopspro-prod describe analysisrun` for the failing
  metric, then fix forward with a new tag. Git still pins the bad digest: revert the
  `deploy(prod)` commit so the desired state matches what runs.
- **Roll back a release that passed the canary:** revert its `deploy(prod)` commit. Argo CD syncs and
  Argo Rollouts runs the previous digest through the same canary.
- **Out of memory / pods Pending:** `kubectl describe node`. The node has 2 GB plus 2 GB swap.

## Cost
- **Credits burning faster than expected:** Billing → Free Tier, and the `devopspro-monthly` budget.
  Stop the node when idle: `aws ec2 stop-instances --instance-ids <id>`.
- **Free plan ending:** destroy the `devopspro-cluster` workspace (Settings → Destruction) unless you
  intend to pay; the other workspaces cost nothing.

## Terraform (HCP Terraform)
- **Drift detected (assessments, if `enable_assessments` is on):** open the workspace's Health tab, then either apply
  to converge or codify the manual change in git.
- **Stuck run / lock:** discard the run in the workspace UI, and never force-unlock during an apply.
