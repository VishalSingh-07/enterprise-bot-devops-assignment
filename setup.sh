#!/usr/bin/env bash

set -euo pipefail

CLUSTER_NAME="demo"
NAMESPACE="demo"
IMAGE="enterprise-bot:dev"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! kind get clusters | grep -qx "${CLUSTER_NAME}"; then
  kind create cluster --name "${CLUSTER_NAME}"
fi

kubectl config use-context "kind-${CLUSTER_NAME}" >/dev/null

kubectl label node "${CLUSTER_NAME}-control-plane" \
  ingress-ready=true --overwrite

kubectl apply --server-side -f \
  https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.12.1/deploy/static/provider/kind/deploy.yaml

kubectl wait --namespace ingress-nginx \
  --for=condition=available deployment/ingress-nginx-controller \
  --timeout=180s

docker build -t "${IMAGE}" "${SCRIPT_DIR}/service"
kind load docker-image "${IMAGE}" --name "${CLUSTER_NAME}"

kubectl create namespace "${NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install demo "${SCRIPT_DIR}/chart" \
  --namespace "${NAMESPACE}" \
  --set image.repository=enterprise-bot \
  --set image.tag=dev \
  --wait

kubectl rollout status deployment/enterprise-bot \
  --namespace "${NAMESPACE}" --timeout=180s

echo "Service deployed in namespace ${NAMESPACE}."
