#!/bin/bash

set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

# --------------------------------
# 1. Update Ubuntu
# --------------------------------
apt-get update
apt-get upgrade -y

# --------------------------------
# 2. Load required kernel modules
# --------------------------------
cat <<EOF | tee /etc/modules-load.d/k8s.conf
overlay
br_netfilter
EOF

modprobe overlay
modprobe br_netfilter

# --------------------------------
# 3. Configure Kubernetes networking
# --------------------------------
cat <<EOF | tee /etc/sysctl.d/k8s.conf
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
EOF

sysctl --system

# --------------------------------
# 4. Disable swap
# --------------------------------
swapoff -a
sed -i '/ swap / s/^/#/' /etc/fstab

# --------------------------------
# 5. install and configure containerd
# --------------------------------

# Install tools needed to download over HTTPS securely
apt-get install -y ca-certificates curl

# Add Docker's official signing key
install -m 0755 -d /etc/apt/keyrings

curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  -o /etc/apt/keyrings/docker.asc

chmod a+r /etc/apt/keyrings/docker.asc

# Add Docker's Ubuntu package repository
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu \
  $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" \
  > /etc/apt/sources.list.d/docker.list

# Refresh package list and install containerd
apt-get update
apt-get install -y containerd.io


# --------------------------------
# 6. Configure containerd
# --------------------------------

# Create the configuration directory
mkdir -p /etc/containerd

# Generate containerd's default configuration
containerd config default > /etc/containerd/config.toml

# Use systemd for cgroup management
sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' \
  /etc/containerd/config.toml

# Restart and enable containerd
systemctl enable --now containerd
systemctl restart containerd


# --------------------------------
# 7. Install Kubernetes components
# --------------------------------

# Install GPG (needed to manage the repository signing key)
apt-get install -y gpg

# Create the directory for repository signing keys
# mkdir -p -m 755 /etc/apt/keyrings => already created the previous steps

# Download and register the Kubernetes signing key
curl -fsSL https://pkgs.k8s.io/core:/stable:/v1.34/deb/Release.key \
  | gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes-apt-keyring.gpg

chmod 644 /etc/apt/keyrings/kubernetes-apt-keyring.gpg

# Add the Kubernetes package repository
echo 'deb [signed-by=/etc/apt/keyrings/kubernetes-apt-keyring.gpg] https://pkgs.k8s.io/core:/stable:/v1.34/deb/ /' \
  > /etc/apt/sources.list.d/kubernetes.list

# Refresh package information
apt-get update

# Install Kubernetes components
apt-get install -y kubelet kubeadm kubectl

# Prevent automatic package upgrades
apt-mark hold kubelet kubeadm kubectl

# Enable kubelet at startup
systemctl enable --now kubelet

# --------------------------------
# 8. Configure Kubernetes Node IP
# --------------------------------

if [ -z "${NODE_IP:-}" ]; then
    echo "ERROR: NODE_IP was not provided!"
    exit 1
fi

echo "Configuring Kubernetes Node IP: $NODE_IP"

echo "KUBELET_EXTRA_ARGS=--node-ip=$NODE_IP" \
  > /etc/default/kubelet

systemctl daemon-reload
systemctl restart kubelet

# --------------------------------
# 9. Verification marker
# --------------------------------
echo "common.sh finished OK on $(hostname) at $(date)" > /etc/provisioned-by-vagrant