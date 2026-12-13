
COMMON_SCRIPT = "scripts/common.sh"
DEPLOY_SCRIPT = "scripts/deploy-k8s-resources.sh"
JOIN_GENERATOR = "scripts/generate-kubeadm-join.sh"

Vagrant.configure("2") do |config|

  config.vm.box = "ubuntu/jammy64"

  nodes = [
    {
      name: "k8s-control",
      ip: "192.168.56.10",
      script: "scripts/k8s-control.sh"
    },
    {
      name: "k8s-worker1",
      ip: "192.168.56.11",
      # script: "scripts/k8s-worker1.sh",
      worker_script: "scripts/k8s-worker.sh"
    },
    {
      name: "k8s-worker2",
      ip: "192.168.56.12",
      # script: "scripts/k8s-worker1.sh",
      worker_script: "scripts/k8s-worker.sh"
    }
  ]

  nodes.each do |node|
    config.vm.define node[:name] do |vm|

      vm.vm.hostname = node[:name]

      vm.vm.network "private_network", ip: node[:ip]

      vm.vm.provider "virtualbox" do |vb|
        vb.memory = 2048
        vb.cpus = 2
      end

      # Common script: runs on ALL nodes
      vm.vm.provision "shell",
        name: "common",
        path: COMMON_SCRIPT,
        env: { "NODE_IP" => node[:ip] }

      # Runs only if the node has a :script key (control plane only)
      # if node[:script]
      if node[:name] == "k8s-control"
        vm.vm.provision "shell",
          name: "#{node[:name]}-setup",
          path: node[:script]
      end

      # Generate a fresh Kubernetes join token on the control plane.
      # This provisioner runs only when explicitly requested.
      if node[:name] == "k8s-control"
        vm.vm.provision "shell",
          name: "generate-kubeadm-join",
          path: JOIN_GENERATOR,
          run: "never"
      end

      # Worker nodes use the generated join command to join the cluster.
      # Run this provisioner every time the worker VM starts.
      if node[:worker_script]
        vm.vm.provision "shell",
          name: "#{node[:name]}-join",
          path: node[:worker_script],
          run: "always"
      end

      # Run application deployment and cleanup provisioners only on the control plane
      if node[:name] == "k8s-control"

        # Deploy application resources when explicitly requested
        vm.vm.provision "shell",
          name: "deploy-k8s-resources",
          path: DEPLOY_SCRIPT,
          run: "never"

        # Remove application resources when explicitly requested
        vm.vm.provision "shell",
          name: "cleanup-k8s-resources",
          path: "scripts/cleanup-k8s-resources.sh",
          run: "never"

      end

    end
  end

end

# Vagrant provisions the machines in the order listed here.
# The control plane must be initialized before generating the join command.
# Generate the join command before starting the worker nodes.
