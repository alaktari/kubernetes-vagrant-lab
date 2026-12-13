
#!/usr/bin/env bash
set -euo pipefail

# Directory containing the Kubernetes application manifests
MANIFEST_DIR="/vagrant/manifests"

# Use kubeadm's admin configuration to connect to the cluster
KUBECONFIG="/etc/kubernetes/admin.conf"
export KUBECONFIG

# Print a clear heading before each operation
section() {
    echo
    echo "========================================"
    echo "$1"
    echo "========================================"
}

# 1. Check Kubernetes access
# Make sure the admin configuration exists and the API server is reachable.
section "1. Checking Kubernetes connection"

if [[ ! -r "$KUBECONFIG" ]]; then
    echo "ERROR: Kubernetes admin configuration not found or not readable."
    exit 1
fi

kubectl cluster-info

# 2. Delete application resources
# Remove resources defined in the manifest directory.
section "2. Cleaning up application resources"

kubectl delete -f "$MANIFEST_DIR/" --ignore-not-found=true

# 3. Verify application cleanup
# Display the remaining Deployments, Pods, and Services.
section "3. Verifying cleanup"

echo "Deployments:"
kubectl get deployments

echo
echo "Pods:"
kubectl get pods -o wide

echo
echo "Services:"
kubectl get services

# 4. Check cluster health
# Confirm that all Kubernetes nodes are still available.
section "4. Checking cluster health"

kubectl get nodes

# 5. Finish
# Application resources are removed; the Kubernetes cluster remains intact.
section "Cleanup completed successfully"
