#!/usr/bin/env bash
#
# Kubernetes lab experiments:
#   1. Self-healing
#   2. Scale down (3 -> 2)
#   3. Scale up (2 -> 4)
#   4. Verify the nginx Service
#
# Run this script from the Fedora host, in the directory containing the Vagrantfile.

set -euo pipefail

DEPLOYMENT="nginx-deployment"
SERVICE="nginx-service"
SERVICE_IP="10.109.57.191"
SERVICE_PORT="80"
CONTROL_VM="k8s-control"

kctl() {
    # All arguments passed to kubectl in this lab are simple words.
    vagrant ssh "$CONTROL_VM" -c "kubectl $*"
}

section() {
    printf '\n========================================\n'
    printf '%s\n' "$1"
    printf '========================================\n'
}

wait_for_rollout() {
    kctl rollout status "deployment/$DEPLOYMENT" --timeout=120s
}

section "Checking the current Deployment"
kctl get deployment "$DEPLOYMENT"
kctl get pods -o wide

section "1. Self-healing: delete one Pod"

POD_TO_DELETE="$(kctl get pods -l app=nginx -o name | head -n 1 | tr -d '\r')"

if [[ -z "$POD_TO_DELETE" ]]; then
    echo "ERROR: No Pod with label app=nginx was found."
    exit 1
fi

echo "Deleting: $POD_TO_DELETE"
kctl delete "$POD_TO_DELETE"

echo "Waiting for the Deployment to return to 3 available replicas..."
wait_for_rollout

echo "Pods after self-healing:"
kctl get pods -o wide
kctl get deployment "$DEPLOYMENT"

section "2. Scale down: 3 replicas -> 2"

kctl scale "deployment/$DEPLOYMENT" --replicas=2
wait_for_rollout

echo "Pods after scaling down:"
kctl get pods -o wide
kctl get deployment "$DEPLOYMENT"

section "3. Scale up: 2 replicas -> 4"

kctl scale "deployment/$DEPLOYMENT" --replicas=4
wait_for_rollout

echo "Pods after scaling up:"
kctl get pods -o wide
kctl get deployment "$DEPLOYMENT"

section "4. Verify the Service"

echo "EndpointSlices for $SERVICE:"
kctl get endpointslices \
    -l "kubernetes.io/service-name=$SERVICE"

echo "Requesting http://$SERVICE_IP:$SERVICE_PORT ..."
vagrant ssh "$CONTROL_VM" -c \
    "curl --fail --silent --show-error --connect-timeout 5 --max-time 10 http://$SERVICE_IP:$SERVICE_PORT"

section "All experiments completed successfully"
echo "The Deployment is left at 4 replicas."