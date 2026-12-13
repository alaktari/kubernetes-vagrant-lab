#!/bin/bash

# these are basic commands for observing your cluster
# it shows what Kubernetes monitors:
#   1. Node       : Whether the machine is healthy and reachable
#   2. Pod        : Whether the Pod is running
#   3. Deployment :	Whether the desired number of replicas exists

set -euo pipefail

# Run cluster inspection commands inside the control-plane VM
vagrant ssh k8s-control -c '
  export KUBECONFIG=/home/vagrant/.kube/config

  echo "------------ Checking nodes ------------"
  kubectl get nodes

  echo "------------ Checking Pods ------------"
  kubectl get pods -o wide

  echo "------------ Checking deployments ------------"
  kubectl get deployments
'