#!/usr/bin/env bash
# Spin up a throwaway local Kubernetes cluster and deploy the chart into it.
set -euo pipefail

IMAGE="${1:-devopspro:local}"
CLUSTER=devopspro

if ! kind get clusters | grep -qx "$CLUSTER"; then
  kind create cluster --name "$CLUSTER" --wait 60s
fi

kind load docker-image "$IMAGE" --name "$CLUSTER"

helm upgrade --install devopspro deploy/helm/devopspro \
  --namespace devopspro-local --create-namespace \
  -f deploy/environments/dev/values.yaml \
  --set image.repository="${IMAGE%%:*}" \
  --set image.tag="${IMAGE##*:}" \
  --set image.digest="" \
  --set image.pullPolicy=Never \
  --set networkPolicy.enabled=false \
  --wait --timeout 2m

helm test devopspro -n devopspro-local
echo
echo "Deployed. Try:  kubectl -n devopspro-local port-forward svc/devopspro 8080:80  then  curl localhost:8080/"
