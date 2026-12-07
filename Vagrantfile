# Zabbix server VM. It joins the same private network (192.168.56.0/24) as the
# 5-tier lab (web01, app01, db01, mc01, rmq01) so it can monitor those hosts.
Vagrant.configure("2") do |config|
  config.ssh.insert_key = false

  config.vm.define "zbx01" do |zbx|
    zbx.vm.box = "eurolinux-vagrant/centos-stream-9"
    zbx.vm.hostname = "zbx01"
    zbx.vm.network "private_network", ip: "192.168.56.10"

    zbx.vm.provider "virtualbox" do |vb|
      vb.memory = 4096
      vb.cpus = 2
    end

    zbx.vm.provision "shell", path: "zabbix-server.sh", privileged: true
  end
end
