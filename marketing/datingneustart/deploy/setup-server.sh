#!/usr/bin/env bash
# Ersteinrichtung und Härtung für einen frischen Hetzner-Server (Ubuntu 24.04).
# Einmal als root ausführen: bash setup-server.sh
#
# Was das Skript absichert (Lehren aus dem Krypto-Miner-Vorfall):
# - SSH nur noch mit Key, kein Passwort-Login, kein Root-Login
# - Firewall lässt nur SSH, HTTP und HTTPS durch
# - fail2ban sperrt Brute-Force-Versuche auf SSH
# - Sicherheitsupdates installieren sich automatisch
# - Docker als einzige Laufzeitumgebung, kein PHP, kein Panel, kein FTP

set -euo pipefail

DEPLOY_USER="deploy"

echo "==> System aktualisieren"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get upgrade -y -qq

echo "==> Grundpakete installieren"
apt-get install -y -qq ufw fail2ban unattended-upgrades ca-certificates curl gnupg

echo "==> Deploy-Benutzer anlegen"
if ! id "$DEPLOY_USER" &>/dev/null; then
  adduser --disabled-password --gecos "" "$DEPLOY_USER"
  usermod -aG sudo "$DEPLOY_USER"
  echo "$DEPLOY_USER ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/90-$DEPLOY_USER
  chmod 440 /etc/sudoers.d/90-$DEPLOY_USER
fi
mkdir -p /home/$DEPLOY_USER/.ssh
if [ -f /root/.ssh/authorized_keys ]; then
  cp /root/.ssh/authorized_keys /home/$DEPLOY_USER/.ssh/authorized_keys
fi
chown -R $DEPLOY_USER:$DEPLOY_USER /home/$DEPLOY_USER/.ssh
chmod 700 /home/$DEPLOY_USER/.ssh
chmod 600 /home/$DEPLOY_USER/.ssh/authorized_keys 2>/dev/null || true

echo "==> SSH härten (nur Key, kein Root)"
mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/99-hardening.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
X11Forwarding no
MaxAuthTries 3
LoginGraceTime 20
EOF
systemctl reload ssh || systemctl reload sshd

echo "==> Firewall aktivieren (nur 22, 80, 443)"
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 443/udp
ufw --force enable

echo "==> fail2ban aktivieren"
cat > /etc/fail2ban/jail.local <<'EOF'
[sshd]
enabled = true
maxretry = 4
bantime = 1h
findtime = 15m
EOF
systemctl enable --now fail2ban

echo "==> Automatische Sicherheitsupdates aktivieren"
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF

echo "==> Docker installieren (offizielles Repo)"
if ! command -v docker &>/dev/null; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" > /etc/apt/sources.list.d/docker.list
  apt-get update -qq
  apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-compose-plugin
fi
usermod -aG docker "$DEPLOY_USER"

echo
echo "Fertig. Ab jetzt gilt:"
echo "  1. Einloggen nur noch als '$DEPLOY_USER' per SSH-Key, Root-Login ist aus."
echo "  2. Deploy-Ordner nach /home/$DEPLOY_USER/datingneustart kopieren."
echo "  3. Dort 'docker compose up -d' ausführen."
echo
echo "Regelmäßig prüfen: 'docker ps' (läuft nur der eine Container?),"
echo "'sudo fail2ban-client status sshd' und 'last -20' (unbekannte Logins?)."
