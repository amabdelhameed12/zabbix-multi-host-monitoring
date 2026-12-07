#!/usr/bin/env bash
# Installs Zabbix 6.4 server, web frontend (Apache) and MariaDB on CentOS Stream 9.
# Database passwords are generated on the first run and stored in a root-only file.
set -euo pipefail

ZBX_REPO="https://repo.zabbix.com/zabbix/6.4/rhel/9/x86_64/zabbix-release-latest-6.4.el9.noarch.rpm"
ZBX_DB="zabbix"
ZBX_DB_USER="zabbix"
CRED_FILE="/root/.zabbix-credentials"
CONFIG="/etc/zabbix/zabbix_server.conf"

# --- credentials (generated once, never committed) ---
if [ ! -f "${CRED_FILE}" ]; then
  umask 077
  {
    echo "DB_ROOT_PASS=$(openssl rand -hex 16)"
    echo "ZBX_DB_PASS=$(openssl rand -hex 16)"
  } > "${CRED_FILE}"
fi
# shellcheck disable=SC1090
source "${CRED_FILE}"

# --- packages ---
rpm -Uvh "${ZBX_REPO}" || true
dnf clean all
dnf install -y mariadb-server zabbix-server-mysql zabbix-web-mysql \
  zabbix-apache-conf zabbix-sql-scripts zabbix-agent2

# --- database ---
systemctl enable --now mariadb

if ! mysql -uroot -p"${DB_ROOT_PASS}" -e "SELECT 1" >/dev/null 2>&1; then
  mysql -uroot <<SQL
ALTER USER 'root'@'localhost' IDENTIFIED BY '${DB_ROOT_PASS}';
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
FLUSH PRIVILEGES;
SQL
fi

DB_EXISTS=$(mysql -uroot -p"${DB_ROOT_PASS}" -N -e "SHOW DATABASES LIKE '${ZBX_DB}'")
if [ -z "${DB_EXISTS}" ]; then
  mysql -uroot -p"${DB_ROOT_PASS}" <<SQL
CREATE DATABASE ${ZBX_DB} CHARACTER SET utf8mb4 COLLATE utf8mb4_bin;
CREATE USER '${ZBX_DB_USER}'@'localhost' IDENTIFIED BY '${ZBX_DB_PASS}';
GRANT ALL PRIVILEGES ON ${ZBX_DB}.* TO '${ZBX_DB_USER}'@'localhost';
SET GLOBAL log_bin_trust_function_creators = 1;
SQL
  zcat /usr/share/zabbix-sql-scripts/mysql/server.sql.gz \
    | mysql --default-character-set=utf8mb4 -u"${ZBX_DB_USER}" -p"${ZBX_DB_PASS}" "${ZBX_DB}"
  mysql -uroot -p"${DB_ROOT_PASS}" -e "SET GLOBAL log_bin_trust_function_creators = 0;"
fi

# --- zabbix server config ---
cp -n "${CONFIG}" "${CONFIG}.backup"
if grep -q '^DBPassword=' "${CONFIG}"; then
  sed -i "s|^DBPassword=.*|DBPassword=${ZBX_DB_PASS}|" "${CONFIG}"
else
  echo "DBPassword=${ZBX_DB_PASS}" >> "${CONFIG}"
fi

# --- firewall ---
systemctl enable --now firewalld
firewall-cmd --permanent --add-port=10051/tcp   # zabbix server (agents -> server)
firewall-cmd --permanent --add-service=http     # web frontend
firewall-cmd --reload

# --- SELinux: allow the web frontend to reach the Zabbix server and the DB ---
setsebool -P httpd_can_connect_zabbix on || true
setsebool -P httpd_can_network_connect_db on || true

# --- services ---
systemctl enable --now zabbix-server zabbix-agent2 httpd php-fpm

echo "Zabbix server is up."
echo "Finish the setup wizard at: http://192.168.56.10/zabbix"
echo "Database credentials are stored in ${CRED_FILE} (root only)."
echo "Default web login after the wizard: Admin / zabbix  -> change it right away."
