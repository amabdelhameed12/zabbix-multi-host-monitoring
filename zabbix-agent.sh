#!/usr/bin/env bash
# Installs and configures the Zabbix agent 2 on a monitored host.
# Works on CentOS Stream 9 (dnf) and Ubuntu 22.04 (apt).
# Usage: sudo ./zabbix-agent.sh <zabbix-server-ip> <hostname-in-zabbix>
set -euo pipefail

SERVER_IP="${1:?usage: $0 <zabbix-server-ip> <hostname-in-zabbix>}"
AGENT_HOSTNAME="${2:?usage: $0 <zabbix-server-ip> <hostname-in-zabbix>}"
CONF="/etc/zabbix/zabbix_agent2.conf"

if command -v dnf >/dev/null 2>&1; then
  rpm -Uvh https://repo.zabbix.com/zabbix/6.4/rhel/9/x86_64/zabbix-release-latest-6.4.el9.noarch.rpm || true
  dnf clean all
  dnf install -y zabbix-agent2
  systemctl enable --now firewalld
  firewall-cmd --permanent --add-port=10050/tcp
  firewall-cmd --reload
elif command -v apt-get >/dev/null 2>&1; then
  wget -q https://repo.zabbix.com/zabbix/6.4/ubuntu/pool/main/z/zabbix-release/zabbix-release_latest_6.4+ubuntu22.04_all.deb
  dpkg -i zabbix-release_latest_6.4+ubuntu22.04_all.deb
  apt-get update
  apt-get install -y zabbix-agent2
  ufw allow 10050/tcp || true
else
  echo "Unsupported OS" >&2
  exit 1
fi

sed -i "s|^Server=.*|Server=${SERVER_IP}|" "${CONF}"
sed -i "s|^ServerActive=.*|ServerActive=${SERVER_IP}|" "${CONF}"
sed -i "s|^Hostname=.*|Hostname=${AGENT_HOSTNAME}|" "${CONF}"

systemctl enable --now zabbix-agent2
systemctl restart zabbix-agent2
echo "Agent ${AGENT_HOSTNAME} reports to ${SERVER_IP}."
