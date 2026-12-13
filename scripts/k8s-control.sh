
#!/bin/bash

set -euo pipefail

# --------------------------------
# 1. Initialize the Kubernetes Control Plane
# --------------------------------

# only if not already set up
if [ ! -f /etc/kubernetes/admin.conf ]; then

    kubeadm init \
        --apiserver-advertise-address=192.168.56.10 \
        --pod-network-cidr=10.244.0.0/16 \
        --cri-socket=unix:///run/containerd/containerd.sock

else
    echo "Control Plane is already initialized. Skipping initialization."
fi

# --------------------------------
# 2. Configure kubectl for vagrant user
# --------------------------------

mkdir -p /home/vagrant/.kube

cp /etc/kubernetes/admin.conf /home/vagrant/.kube/config

chown -R vagrant:vagrant /home/vagrant/.kube

echo "Control Plane initialization completed successfully!"

# --------------------------------
# 3. Install Flannel CNI
# --------------------------------

echo "Installing Flannel CNI..."

export KUBECONFIG=/etc/kubernetes/admin.conf

kubectl apply -f https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml

echo "Flannel installation submitted successfully!"

# --------------------------------
# 4. Generate Worker Join Command
# --------------------------------

echo "Generating Worker join command..."

JOIN_COMMAND=$(kubeadm token create --print-join-command)

printf '%s --cri-socket=unix:///run/containerd/containerd.sock\n' \
    "$JOIN_COMMAND" > /vagrant/scripts/kubeadm-join.sh

chmod 700 /vagrant/scripts/kubeadm-join.sh

echo "Worker join command generated successfully!"