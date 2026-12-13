
#!/bin/bash
set -euo pipefail

# Use the Kubernetes admin configuration.
export KUBECONFIG=/etc/kubernetes/admin.conf

# Directory for locally generated credentials.
SECRET_DIR="/vagrant/.secrets"
JOIN_FILE="$SECRET_DIR/kubeadm-join-command"

# Check that Kubernetes is initialized.
if [ ! -f "$KUBECONFIG" ]; then
    echo "ERROR: Kubernetes is not initialized."
    exit 1
fi

# Generate a fresh join command.
mkdir -p "$SECRET_DIR"
kubeadm token create --print-join-command > "$JOIN_FILE"

# Restrict access to the generated command.
chmod 600 "$JOIN_FILE"

echo "Kubernetes join command generated successfully!"
