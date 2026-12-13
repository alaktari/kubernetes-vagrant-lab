# Kubernetes Cluster Lab with Vagrant, VirtualBox & kubeadm

![Kubernetes Vagrant Lab](/images/kubernetes-vagrant-lab.png)

<p align="center">
  <strong>A repeatable, local Kubernetes lab with one control plane and two worker nodes.</strong>
  <br />
  Build the cluster, deploy an application, explore Kubernetes behavior, and clean up — all from your own machine.
</p>

---

## Table of contents

- [1. What is this project?](#1-what-is-this-project)
- [2. What you will learn](#2-what-you-will-learn)
- [3. Architecture](#3-architecture)
- [4. Tools and technologies](#4-tools-and-technologies)
- [5. Requirements](#5-requirements)
- [6. Project structure](#6-project-structure)
- [7. How the automation works](#7-how-the-automation-works)
- [8. Setup: from a fresh clone to a working cluster](#8-setup-from-a-fresh-clone-to-a-working-cluster)
- [9. Deploy the sample Nginx application](#9-deploy-the-sample-nginx-application)
- [10. Explore and experiment](#10-explore-and-experiment)
- [11. Clean up application resources](#11-clean-up-application-resources)
- [12. Stop, restart, and destroy the lab](#12-stop-restart-and-destroy-the-lab)
- [13. Rejoin a worker safely](#13-rejoin-a-worker-safely)
- [14. Troubleshooting](#14-troubleshooting)
- [15. Security and Git hygiene](#15-security-and-git-hygiene)
- [16. Useful Kubernetes commands](#16-useful-kubernetes-commands)
- [17. Learning path](#17-learning-path)
- [18. References](#18-references)

---

## 1. What is this project?

This repository builds a small **multi-node Kubernetes cluster locally** using Vagrant and VirtualBox.

Instead of using a managed Kubernetes service or cloud infrastructure, Vagrant creates three Ubuntu virtual machines on your computer:

| Node | Role | Private IP |
|---|---|---:|
| `k8s-control` | Kubernetes control plane | `192.168.56.10` |
| `k8s-worker1` | Worker node | `192.168.56.11` |
| `k8s-worker2` | Worker node | `192.168.56.12` |

The cluster is initialized with **kubeadm**. The nodes use **containerd** as their container runtime and **Flannel** as the Container Network Interface (CNI).

After the cluster is ready, the project deploys a simple Nginx application using a Kubernetes Deployment and a ClusterIP Service. Helper scripts let you inspect the cluster and run experiments such as deleting Pods and scaling a Deployment.

The goal is to learn how the pieces fit together and to make the lab repeatable: another person can clone the repository, create their own local cluster, generate their own temporary worker-join token, and run the same exercises.

> **Scope:** This is a learning lab, not a production Kubernetes design. It uses local virtual machines, a simple network layout, and administrative access intended for a personal development environment.

## 2. What you will learn

By working through the project, you can practise:

- The difference between a Kubernetes control plane and worker nodes.
- How Vagrant creates and configures virtual machines.
- How `kubeadm init` bootstraps a control plane.
- How `kubeadm join` securely bootstraps worker nodes.
- Why Kubernetes needs a CNI plugin and how Flannel provides Pod networking.
- The roles of Pods, Deployments, ReplicaSets, Services, and EndpointSlices.
- How Kubernetes schedules Pods and replaces deleted Pods to maintain the desired state.
- How scaling a Deployment changes the number of running replicas.
- How Vagrant provisioners automate repeatable setup and maintenance tasks.
- How to keep generated credentials out of a public Git repository.

## 3. Architecture

### High-level layout

The Fedora host runs the virtual machines through VirtualBox. The three VMs communicate over a private host-only network. Kubernetes then provides a separate Pod network across the nodes.

```mermaid
flowchart TB
    HOST["Fedora host<br/>Vagrant project"]
    VB["VirtualBox"]

    HOST --> VB

    subgraph LAB["Virtual machines · private network 192.168.56.0/24"]
      direction LR
      CP["k8s-control<br/>192.168.56.10<br/><br/>kube-apiserver<br/>etcd<br/>scheduler<br/>controller-manager<br/>kubelet + containerd"]
      W1["k8s-worker1<br/>192.168.56.11<br/><br/>kubelet + containerd<br/>Flannel<br/>Application Pods"]
      W2["k8s-worker2<br/>192.168.56.12<br/><br/>kubelet + containerd<br/>Flannel<br/>Application Pods"]
    end

    VB --> CP
    VB --> W1
    VB --> W2

    CP <--> W1
    CP <--> W2
    W1 <--> W2

    NET["Flannel Pod network<br/>10.244.0.0/16"]
    W1 --- NET
    W2 --- NET
```

### What each component does

| Component | Responsibility |
|---|---|
| Fedora host | Runs Vagrant and manages the local project. |
| Vagrant | Creates the VMs and runs their provisioning scripts. |
| VirtualBox | Provides the virtual hardware and network adapters. |
| Control plane | Stores cluster state and coordinates the cluster. |
| Worker nodes | Run application Pods scheduled by Kubernetes. |
| containerd | Runs containers on the Kubernetes nodes. |
| kubeadm | Initializes the control plane and joins worker nodes. |
| kubelet | Keeps the node's Pods running and reports node status. |
| Flannel | Provides Pod-to-Pod networking across nodes. |
| kubectl | Sends administrative requests to the Kubernetes API. |
| Nginx Deployment | Maintains the desired number of Nginx Pod replicas. |
| ClusterIP Service | Gives the Nginx Pods a stable in-cluster virtual IP and load-balances traffic to ready endpoints. |

### Two networks are involved

Do not confuse the VM network with the Kubernetes Pod network.

| Network | Example | Purpose |
|---|---|---|
| VM private network | `192.168.56.0/24` | Communication between the VMs and from the host to the VMs. |
| Pod network | `10.244.0.0/16` | Communication between Kubernetes Pods, including Pods on different nodes. |
| Service network | ClusterIP addresses, for example the Nginx Service IP | Stable virtual addresses for accessing Kubernetes Services from inside the cluster. |

The exact ClusterIP assigned to a Service can change when the cluster or Service is recreated. Always retrieve it with `kubectl`; do not assume a previous IP will remain the same.

### Network-interface note

The VMs have both a NAT adapter and a host-only adapter. In this lab, the private node addresses use the host-only interface (commonly `enp0s8` in the Ubuntu guests). Flannel must advertise/use the correct node-facing interface; selecting the NAT interface (commonly `enp0s3`) can cause cross-node Pod traffic to fail.

If your interface names differ, inspect them inside each VM:

```bash
ip -br address
```

The correct interface is the one carrying the node's `192.168.56.x` private address.

## 4. Tools and technologies

| Tool | How it is used |
|---|---|
| Fedora Linux | Host operating system used for this lab. |
| Vagrant | VM lifecycle and provisioning automation. |
| VirtualBox | VM provider. |
| Ubuntu Server 22.04 LTS (`ubuntu/jammy64`) | Guest operating system for all nodes. |
| Kubernetes / kubeadm | Cluster orchestration and cluster bootstrap. |
| containerd | Container runtime. |
| Flannel (VXLAN backend) | Pod networking between nodes. |
| kubectl | Kubernetes command-line client. |
| Nginx | Sample workload used for Deployment and Service exercises. |
| Bash | Provisioning and helper scripts. |
| Git | Source control and sharing the lab. |

### Versions observed in this lab

The following versions were observed in the working environment documented for this repository. They are a snapshot of this lab, not a promise that every future clone will install exactly the same versions. Check the provisioning scripts when changing versions.

| Component | Observed version |
|---|---|
| Guest OS | Ubuntu 22.04.5 LTS |
| Kubernetes | v1.34.13 |
| containerd | 2.4.2 |
| VirtualBox on host | 7.2 |
| Vagrant box | `ubuntu/jammy64` (box version observed: `20241002.0.0`) |
| Flannel | VXLAN backend |

## 5. Requirements

### Host requirements

Install the following on the computer that will run the lab:

1. **A Linux host** — the documented host for this project is Fedora.
2. **VirtualBox** — the hypervisor used by Vagrant.
3. **Vagrant** — used to create and provision the VMs.
4. **Git** — to clone and manage the repository.
5. **A terminal** — to run the commands in this README.

Use versions compatible with one another. VirtualBox and its host kernel modules must be working before starting the VMs.

### Hardware recommendations

The Vagrantfile assigns **2 GB RAM and 2 virtual CPUs to each VM**. For three VMs, that is 6 GB of guest RAM and 6 virtual CPUs in total.

Recommended host capacity:

- At least 8 GB of RAM; 12–16 GB is more comfortable.
- A multi-core CPU with hardware virtualization enabled.
- Around 25–40 GB of free disk space for the VMs, box image, and container images.
- A working internet connection for downloading the Vagrant box, packages, and container images.

Close other memory-heavy applications if the host struggles to run all three VMs.

### Network requirements

- The host-only network must be available in VirtualBox.
- The addresses `192.168.56.10`, `192.168.56.11`, and `192.168.56.12` must be available.
- The private subnet must not conflict with another network already used on your computer.
- The VMs need internet access through their NAT adapters during initial setup to download packages and images.

## 6. Project structure

The repository is organized as follows:

```text
k8s_practice/
├── .gitignore
├── Vagrantfile
├── manifests/
│   ├── nginx-deployment.yaml
│   └── nginx-service.yaml
└── scripts/
    ├── cleanup-k8s-resources.sh
    ├── cluster_observing.sh
    ├── common.sh
    ├── deploy-k8s-resources.sh
    ├── generate-kubeadm-join.sh
    ├── k8s-control.sh
    ├── k8s-experiments.sh
    └── k8s-worker.sh
```

Some paths are generated locally and should not be committed:

```text
.vagrant/       # Vagrant's local VM metadata
.secrets/       # Generated Kubernetes join command
```

### File responsibilities

| File | Purpose |
|---|---|
| `Vagrantfile` | Defines the three VMs, their IP addresses, providers, and provisioners. |
| `scripts/common.sh` | Performs common node preparation shared by all VMs. |
| `scripts/k8s-control.sh` | Installs/configures the control plane and initializes Kubernetes. |
| `scripts/k8s-worker.sh` | Checks worker membership and joins/rejoins the worker when needed. |
| `scripts/generate-kubeadm-join.sh` | Generates a fresh kubeadm worker-join command on the control plane. |
| `scripts/deploy-k8s-resources.sh` | Applies the application manifests. |
| `scripts/cleanup-k8s-resources.sh` | Deletes the application resources and verifies cleanup. |
| `scripts/cluster_observing.sh` | Helper script for inspecting cluster state. |
| `scripts/k8s-experiments.sh` | Helper script for running the Pod and Deployment experiments. |
| `manifests/nginx-deployment.yaml` | Defines the Nginx Deployment and desired Pod replicas. |
| `manifests/nginx-service.yaml` | Defines the ClusterIP Service that exposes the Nginx Pods inside the cluster. |
| `.gitignore` | Prevents generated local state and credentials from being committed. |

## 7. How the automation works

This project uses **Vagrant shell provisioners**. Each provisioner has a name, a script path, and a run policy.

### Provisioner run policies

| Policy | Meaning in this project |
|---|---|
| Default (not specified) | Runs during the first `vagrant up` provisioning; Vagrant normally skips it on later starts unless provisioning is forced. |
| `run: "always"` | Runs whenever that VM is brought up/reloaded with provisioning enabled. The worker join script uses this so it can check the worker's current membership. |
| `run: "never"` | Does not run automatically. It is run explicitly with `vagrant provision --provision-with ...`. The token generator, app deployment, and app cleanup use this policy. |

### Why generate a join command dynamically?

A worker uses `kubeadm join` to establish trust with the control plane and register itself with the cluster. The join command contains a bootstrap token and a CA certificate hash.

This project does **not** store a real join token in the repository. Instead:

1. The control plane creates a new bootstrap token.
2. The full join command is written to a local shared-folder file:
   `.secrets/kubeadm-join-command`.
3. Each worker reads that file when its join provisioner runs.
4. The `.secrets/` directory is ignored by Git.

The default kubeadm bootstrap-token lifetime is 24 hours. Generate a fresh command when the existing token has expired or before a new worker join operation.

### Worker idempotency and safe rejoining

The worker script is designed to handle repeated provisioning:

- If the worker is already registered in the Kubernetes API, it reports that state and skips joining.
- If the Node object is missing but the worker still has old local kubeadm configuration, the script resets the previous local kubeadm state before attempting to join again.
- If it is a fresh worker, it runs the generated join command.

This is useful in a lab when a Node object has been deleted from the control plane but the VM still contains its previous local configuration.

**Important:** This is a lab-oriented recovery flow. It is not a general-purpose node-repair controller. A worker that is registered but `NotReady` is not automatically reset; investigate its health instead of repeatedly joining it.

## 8. Setup: from a fresh clone to a working cluster

Run the following commands from the **Fedora host**, in the project directory, unless a step explicitly says to enter a VM.

### Step 1 — Clone the repository

Replace the placeholder with the repository URL:

```bash
git clone <YOUR_REPOSITORY_URL>
cd k8s_practice
```

If you already have the project locally, simply enter its directory:

```bash
cd ~/Desktop/k8s_practice
```

### Step 2 — Check the project files

```bash
tree -a -L 3
```

Confirm that the `Vagrantfile`, `scripts/`, and `manifests/` directory are present.

### Step 3 — Check the installed tools

```bash
vagrant --version
VBoxManage --version
git --version
```

Check that VirtualBox can run a VM before continuing.

### Step 4 — Start the control plane first

```bash
vagrant up k8s-control
```

This creates the control-plane VM and runs its initial provisioning scripts. The control-plane setup should initialize the Kubernetes API server and configure the cluster.

Check the VM state:

```bash
vagrant status
```

Check the control plane:

```bash
vagrant ssh k8s-control -c "sudo kubectl --kubeconfig=/etc/kubernetes/admin.conf get nodes"
```

At this point, it is normal for only `k8s-control` to appear.

### Step 5 — Generate a fresh worker-join command

Run this on the Fedora host:

```bash
vagrant provision k8s-control --provision-with generate-kubeadm-join
```

The script runs inside the control-plane VM and writes the generated command to:

```text
/vagrant/.secrets/kubeadm-join-command
```

Because `/vagrant` is the Vagrant shared project folder, the same file is available to the workers and to the host project directory.

Do not print the file contents into a terminal recording, issue, screenshot, or public chat. It contains a temporary bootstrap credential.

### Step 6 — Start the worker nodes

Only after the join command has been generated, run:

```bash
vagrant up k8s-worker1 k8s-worker2
```

Vagrant creates the worker VMs, runs their common setup, and executes the worker join provisioner.

The worker provisioner is configured with `run: "always"` so it can check membership on later VM starts too. The script itself decides whether a join is needed.

### Step 7 — Verify all nodes

```bash
vagrant ssh k8s-control -c "kubectl get nodes -o wide"
```

Expected result: all three nodes should eventually show `Ready`.

Also inspect the system Pods:

```bash
vagrant ssh k8s-control -c "kubectl get pods -A -o wide"
```

Check the Flannel Pods:

```bash
vagrant ssh k8s-control -c "kubectl get pods -A | grep -i flannel"
```

If a node is still `NotReady`, wait briefly for networking to settle, then inspect the node and CNI Pods before deploying the sample application.

### Step 8 — Check cluster information

```bash
vagrant ssh k8s-control -c "kubectl cluster-info"
```

The Kubernetes API server should be reachable at the control-plane private address on port `6443`.

At this point, the basic cluster is ready.

## 9. Deploy the sample Nginx application

The project includes two Kubernetes manifests:

- `nginx-deployment.yaml` — defines the Nginx application and desired number of replicas.
- `nginx-service.yaml` — exposes those Pods through a ClusterIP Service.

### Step 1 — Deploy the application

Run from the Fedora host:

```bash
vagrant provision k8s-control --provision-with deploy-k8s-resources
```

The deploy script applies the manifests from `/vagrant/manifests/` inside the control-plane VM.

### Step 2 — Inspect the Deployment and Pods

```bash
vagrant ssh k8s-control -c "kubectl get deployments"
vagrant ssh k8s-control -c "kubectl get pods -o wide"
```

Wait until the Deployment reports the desired number of available replicas.

### Step 3 — Inspect the Service

```bash
vagrant ssh k8s-control -c "kubectl get services"
```

Get the Service's current ClusterIP:

```bash
vagrant ssh k8s-control -c "kubectl get service nginx-service"
```

### Step 4 — Test Nginx from inside the cluster

A ClusterIP Service is intended for access from within the cluster. The Fedora host normally cannot route directly to the Kubernetes Service CIDR.

Open a shell on the control plane:

```bash
vagrant ssh k8s-control
```

Inside the VM, run:

```bash
SERVICE_IP=$(kubectl get service nginx-service -o jsonpath='{.spec.clusterIP}')
echo "$SERVICE_IP"
curl -I "http://${SERVICE_IP}"
curl "http://${SERVICE_IP}"
```

A successful response should include an HTTP success status and the Nginx welcome page.

Exit the VM:

```bash
exit
```

### Step 5 — Inspect Service endpoints

```bash
vagrant ssh k8s-control -c \
  "kubectl get endpointslices -l kubernetes.io/service-name=nginx-service"
```

EndpointSlices show the backend Pod addresses selected for the Service.

## 10. Explore and experiment

The project includes `cluster_observing.sh` and `k8s-experiments.sh` to make inspection and practice easier. Read each script before running it so you know which resources it changes.

Useful manual exercises are shown below.

### Experiment A — Delete a Pod

First list the Pods:

```bash
vagrant ssh k8s-control -c "kubectl get pods -o wide"
```

Delete one Nginx Pod (replace the name with an actual Pod name):

```bash
vagrant ssh k8s-control -c "kubectl delete pod <NGINX_POD_NAME>"
```

Watch the Deployment create a replacement:

```bash
vagrant ssh k8s-control -c "kubectl get pods -w"
```

**What to observe:** A Deployment manages ReplicaSets, and the ReplicaSet works to keep the desired number of Pods running. Deleting a Pod does not delete the desired replica count.

### Experiment B — Scale the Deployment

Scale to two replicas:

```bash
vagrant ssh k8s-control -c \
  "kubectl scale deployment nginx-deployment --replicas=2"
```

Then scale to four:

```bash
vagrant ssh k8s-control -c \
  "kubectl scale deployment nginx-deployment --replicas=4"
```

Inspect the result:

```bash
vagrant ssh k8s-control -c "kubectl get deployment nginx-deployment"
vagrant ssh k8s-control -c "kubectl get pods -o wide"
```

**What to observe:** Kubernetes reconciles the actual number of Pods with the desired replica count.

### Experiment C — Observe Service endpoints

```bash
vagrant ssh k8s-control -c \
  "kubectl get endpointslices -l kubernetes.io/service-name=nginx-service"
```

As Pods are added, removed, or become unready, the Service's usable endpoints are updated.

### Experiment D — Test the Service again

Enter the control-plane VM and curl the current ClusterIP:

```bash
vagrant ssh k8s-control
```

```bash
SERVICE_IP=$(kubectl get service nginx-service -o jsonpath='{.spec.clusterIP}')
curl "http://${SERVICE_IP}"
exit
```

The Service should continue routing requests to ready Nginx Pods.

## 11. Clean up application resources

The cleanup script removes the application resources defined by the manifests. It does **not** delete the Kubernetes cluster, VMs, Flannel, or Kubernetes system components.

Run cleanup through Vagrant:

```bash
vagrant provision k8s-control --provision-with cleanup-k8s-resources
```

This is important: the script uses `/etc/kubernetes/admin.conf`, which exists inside the control-plane VM. Running it directly on Fedora with `./scripts/cleanup-k8s-resources.sh` will fail unless you have separately configured a host kubeconfig.

The cleanup script:

1. Checks that the Kubernetes admin kubeconfig is readable.
2. Confirms it can reach the cluster API.
3. Deletes the resources in `/vagrant/manifests/`.
4. Displays remaining Deployments, Pods, and Services.
5. Checks that the Kubernetes nodes are still present.

After cleanup, the built-in `kubernetes` Service and system Pods are expected to remain. The application Deployment and `nginx-service` should be gone.

Verify:

```bash
vagrant ssh k8s-control -c "kubectl get deployments"
vagrant ssh k8s-control -c "kubectl get services"
vagrant ssh k8s-control -c "kubectl get nodes"
```

## 12. Stop, restart, and destroy the lab

These operations have different effects. Choose the one that matches what you want.

### Option A — Halt the VMs

```bash
vagrant halt
```

- Powers off the VMs.
- Keeps their virtual disks and installed cluster state.
- Keeps the repository files on the host.

Start them again in a safe order:

```bash
vagrant up k8s-control
vagrant up k8s-worker1 k8s-worker2
```

The worker join provisioner checks membership when the workers are brought up. Already-registered workers should be skipped.

### Option B — Reload a VM

```bash
vagrant reload k8s-control
```

This reboots the VM. Add `--provision` only when you intentionally want to force all applicable provisioners to run.

### Option C — Destroy the VMs

```bash
vagrant destroy
```

Or without an interactive confirmation:

```bash
vagrant destroy -f
```

This removes the Vagrant-managed VMs and their virtual disks, including the installed Kubernetes cluster stored inside those VMs.

It does **not** delete the project directory on Fedora. Your Vagrantfile, scripts, manifests, and README remain.

To build a fresh lab after destroying the VMs:

```bash
vagrant up k8s-control
vagrant provision k8s-control --provision-with generate-kubeadm-join
vagrant up k8s-worker1 k8s-worker2
```

Then deploy the application again if needed.

## 13. Rejoin a worker safely

The worker join script is designed to handle a common lab scenario: a worker's Kubernetes Node object was deleted, but the VM still contains its old local kubeadm configuration.

### Example: Rejoin both workers

First, delete the Node objects from the control plane:

```bash
vagrant ssh k8s-control -c \
  "kubectl delete node k8s-worker1 k8s-worker2"
```

Generate a fresh join command:

```bash
vagrant provision k8s-control --provision-with generate-kubeadm-join
```

Then trigger the worker join provisioners.

If the workers are powered off:

```bash
vagrant up k8s-worker1 k8s-worker2
```

If the workers are already running:

```bash
vagrant provision k8s-worker1 --provision-with k8s-worker1-join
vagrant provision k8s-worker2 --provision-with k8s-worker2-join
```

Finally, verify:

```bash
vagrant ssh k8s-control -c "kubectl get nodes -o wide"
```

### What the worker script checks

| Situation | Expected action |
|---|---|
| Worker is registered in the API | Skip the join. |
| Node object is missing and old local kubeadm config exists | Reset local kubeadm state, then join with the generated command. |
| Worker is new and has no kubelet configuration | Join with the generated command. |
| Worker is registered but `NotReady` | Do not blindly reset; investigate the node's health. |

`kubeadm reset` is a best-effort reset. It does not remove every CNI configuration or every network rule. This lab reuses Flannel, but a different CNI or a more complex environment may need additional, carefully planned cleanup.

## 14. Troubleshooting

### Worker VMs start, but no worker nodes appear

**Possible cause:** The generated join command was not created before the workers were provisioned, or the worker join provisioner did not run.

Check the generated file on the Fedora host:

```bash
ls -l .secrets/kubeadm-join-command
```

Do not display its contents publicly. If the file is missing or its token has expired, regenerate it:

```bash
vagrant provision k8s-control --provision-with generate-kubeadm-join
```

Then run the worker join provisioners:

```bash
vagrant provision k8s-worker1 --provision-with k8s-worker1-join
vagrant provision k8s-worker2 --provision-with k8s-worker2-join
```

### Vagrant says “Machine already provisioned”

Vagrant normally runs provisioners once. The worker join provisioner is configured with `run: "always"` so it can run during a normal worker start. If the VM is already running and you need to execute the provisioner again, use:

```bash
vagrant provision k8s-worker1 --provision-with k8s-worker1-join
```

### Worker says “already registered” but is `NotReady`

The join script intentionally does not reset a worker just because its status is `NotReady`.

Inspect it:

```bash
vagrant ssh k8s-control -c "kubectl describe node k8s-worker1"
vagrant ssh k8s-control -c "kubectl get pods -A -o wide"
```

Then inspect the worker's kubelet and networking state:

```bash
vagrant ssh k8s-worker1
sudo systemctl status kubelet
ip -br address
exit
```

Look at the actual error before deciding whether a reset is necessary.

### Nginx Service does not respond

Check the application:

```bash
vagrant ssh k8s-control -c "kubectl get pods -o wide"
vagrant ssh k8s-control -c "kubectl get services"
vagrant ssh k8s-control -c \
  "kubectl get endpointslices -l kubernetes.io/service-name=nginx-service"
```

Test the ClusterIP from inside the cluster, not directly from the Fedora host:

```bash
vagrant ssh k8s-control
SERVICE_IP=$(kubectl get service nginx-service -o jsonpath='{.spec.clusterIP}')
curl -v "http://${SERVICE_IP}"
exit
```

### Pods on different nodes cannot communicate

Check the node-facing network interface and Flannel:

```bash
vagrant ssh k8s-control -c "ip -br address"
vagrant ssh k8s-control -c "kubectl get pods -A | grep -i flannel"
vagrant ssh k8s-control -c "kubectl get nodes -o wide"
```

For this lab, Flannel should use the host-only interface carrying the `192.168.56.x` address, not the NAT interface.

### Cleanup script says admin.conf is missing

Run cleanup through the control-plane provisioner:

```bash
vagrant provision k8s-control --provision-with cleanup-k8s-resources
```

Do not run the script directly on Fedora unless you intentionally configure a suitable kubeconfig on the host.

### VirtualBox Guest Additions warning

Vagrant may report that the Guest Additions version inside the VM differs from the installed VirtualBox version. If the shared folder still mounts at `/vagrant`, the warning may not block this lab. If shared-folder mounting fails, resolve the Guest Additions compatibility issue before relying on the shared scripts and `.secrets` file.

## 15. Security and Git hygiene

### Never commit generated join credentials

The generated join command contains a bootstrap token. Keep it local.

The project should ignore at least:

```gitignore
# Vagrant local VM state
.vagrant/

# Generated Kubernetes bootstrap credentials
.secrets/

# Local environment files
.env
.env.*

# Logs and temporary files
*.log
*.tmp

# Python cache
__pycache__/
*.py[cod]
```

The correct filename is **`.gitignore`**. A file named `.ignore` is not Git's standard ignore file.

### Check before committing

```bash
git status --short
git status --ignored
```

Make sure `.secrets/` is not staged or tracked. `.gitignore` does not remove a file that Git already tracks. If a credential was committed previously, remove it from tracking and invalidate/rotate the exposed token.

### Remove the local token file when it is no longer needed

After all workers have joined successfully, you can remove the generated command from the host project directory:

```bash
rm -rf .secrets
```

If you later need to join or rejoin a worker, generate a new command first:

```bash
vagrant provision k8s-control --provision-with generate-kubeadm-join
```

Treat the join command as a credential even though it is short-lived.

## 16. Useful Kubernetes commands

Run these inside the control-plane VM, or prefix them with `vagrant ssh k8s-control -c "..."` from Fedora.

| Task | Command |
|---|---|
| List nodes | `kubectl get nodes -o wide` |
| List all Pods | `kubectl get pods -A -o wide` |
| List Deployments | `kubectl get deployments` |
| List Services | `kubectl get services` |
| List ReplicaSets | `kubectl get replicasets` |
| Describe a node | `kubectl describe node <NODE_NAME>` |
| Describe a Pod | `kubectl describe pod <POD_NAME>` |
| View Pod logs | `kubectl logs <POD_NAME>` |
| Watch Pods | `kubectl get pods -w` |
| Scale Nginx | `kubectl scale deployment nginx-deployment --replicas=3` |
| View Service endpoints | `kubectl get endpointslices -l kubernetes.io/service-name=nginx-service` |
| View cluster information | `kubectl cluster-info` |

## 17. Learning path

A suggested order for working through the lab:

1. **Infrastructure:** Understand Vagrant, VirtualBox, VM networking, and the three node roles.
2. **Cluster bootstrap:** Read `common.sh` and `k8s-control.sh`; understand what `kubeadm init` creates.
3. **Worker bootstrap:** Read `generate-kubeadm-join.sh` and `k8s-worker.sh`; understand bootstrap tokens and `kubeadm join`.
4. **Networking:** Follow Flannel, Pod CIDRs, node interfaces, and Service networking.
5. **Workloads:** Read the Nginx Deployment manifest and observe Pods and ReplicaSets.
6. **Services:** Read the Service manifest and inspect its ClusterIP and EndpointSlices.
7. **Reconciliation:** Delete Pods and scale the Deployment; observe Kubernetes restoring the desired state.
8. **Operations:** Practise application cleanup, worker rejoining, stopping VMs, and destroying the lab.
9. **Security:** Review `.gitignore` and verify that generated join credentials are never committed.

## 18. References

Use the official documentation to go deeper:

- [Vagrant documentation](https://developer.hashicorp.com/vagrant/docs)
- [Vagrant shell provisioner](https://developer.hashicorp.com/vagrant/docs/provisioning/shell)
- [Kubernetes kubeadm documentation](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/)
- [kubeadm init](https://kubernetes.io/docs/reference/setup-tools/kubeadm/kubeadm-init/)
- [kubeadm join](https://kubernetes.io/docs/reference/setup-tools/kubeadm/kubeadm-join/)
- [kubeadm token](https://kubernetes.io/docs/reference/setup-tools/kubeadm/kubeadm-token/)
- [kubeadm reset](https://kubernetes.io/docs/reference/setup-tools/kubeadm/kubeadm-reset/)
- [Flannel documentation](https://github.com/flannel-io/flannel)

---

<p align="center">
  <strong>Built for learning. Automated for repeatability. Documented for the next person.</strong>
</p>