
#!/bin/bash

set -euo pipefail

# --------------------------------
# 1. Configure kubectl
# --------------------------------

export KUBECONFIG=/etc/kubernetes/admin.conf

# --------------------------------
# 2. Deploy Kubernetes Manifests
# --------------------------------

echo "Deploying application manifests..."

kubectl apply -f /vagrant/manifests/

echo "Application manifests applied successfully!"

# --------------------------------
# 3. Wait for Deployment
# --------------------------------

echo "Waiting for Nginx Pods to become ready..."

kubectl rollout status deployment/nginx-deployment --timeout=180s

# --------------------------------
# 4. Verify Deployment and Pods
# --------------------------------

echo "Checking deployments..."

kubectl get deployments

echo "Checking Pods..."

kubectl get pods -o wide

# --------------------------------
# 5. Verify Services
# --------------------------------

echo "Checking Services..."

kubectl get services # confirms that nginx-service exists

echo "Checking Nginx Service endpoints..."

kubectl get endpoints nginx-service # shows the Pod IP addresses and ports selected by the Service