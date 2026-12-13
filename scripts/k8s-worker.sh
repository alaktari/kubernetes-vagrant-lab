
#!/bin/bash
set -euo pipefail

# ----------------------------------------
# 1. Configuration
# ----------------------------------------

JOIN_FILE="/vagrant/.secrets/kubeadm-join-command"
API_SERVER="192.168.56.10:6443"
NODE_NAME="$(hostname)"

# Use the local kubelet identity to check cluster registration.
KUBELET_CONFIG="/etc/kubernetes/kubelet.conf"

# ----------------------------------------
# 2. Check whether the worker is registered
# ----------------------------------------

echo "Checking Kubernetes membership for ${NODE_NAME}..."

if [[ -f "$KUBELET_CONFIG" ]] &&
   kubectl --kubeconfig="$KUBELET_CONFIG" \
     --server="https://${API_SERVER}" \
     get node "$NODE_NAME" >/dev/null 2>&1; then

    echo "Worker ${NODE_NAME} is already registered."
    echo "Skipping join."
    exit 0
fi

# ----------------------------------------
# 3. Clean up stale worker configuration
# ----------------------------------------

if [[ -f "$KUBELET_CONFIG" ]]; then
    echo "Stale local configuration detected."
    echo "Resetting previous kubeadm configuration..."

    kubeadm reset -f

    echo "Previous worker configuration reset."
fi

# ----------------------------------------
# 4. Check the generated join command
# ----------------------------------------

if [[ ! -s "$JOIN_FILE" ]]; then
    echo "ERROR: Join command not found!"
    echo "Generate it on the control plane first."
    exit 1
fi

# ----------------------------------------
# 5. Join the Kubernetes cluster
# ----------------------------------------

echo "Joining ${NODE_NAME} to Kubernetes..."

bash "$JOIN_FILE"

echo "Worker ${NODE_NAME} successfully joined!"

# ----------------------------------------
# 6. Finish
# ----------------------------------------

echo "Worker provisioning completed."
