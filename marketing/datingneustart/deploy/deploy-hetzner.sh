#!/usr/bin/env bash
# Vollautomatisches Deployment von datingneustart.de auf Hetzner Cloud.
#
# Der Server konfiguriert sich komplett selbst per cloud-init (Härtung, Docker,
# Website), es ist kein SSH-Zugriff durch das Skript nötig. Die Site-Dateien
# werden als gepacktes Archiv in die cloud-init-Konfiguration eingebettet.
#
# Voraussetzungen:
#   - HCLOUD_TOKEN als Umgebungsvariable (Hetzner Cloud API-Token, Read/Write)
#   - Ausführung aus dem deploy/-Ordner (Caddyfile, docker-compose.yml, site/)
#   - optional: angelo_ssh_key.pub im Ordner, dann wird der Key hinterlegt.
#     Ohne Key bleibt der Zugriff über die Hetzner-Webkonsole möglich.
#
# Aufruf: HCLOUD_TOKEN=... bash deploy-hetzner.sh

set -euo pipefail

API="https://api.hetzner.cloud/v1"
NAME="datingneustart"
SERVER_TYPE="${SERVER_TYPE:-cx22}"
LOCATION="${LOCATION:-nbg1}"
IMAGE="ubuntu-24.04"

CURL_OPTS=(-sS)
[ -f /root/.ccr/ca-bundle.crt ] && CURL_OPTS+=(--cacert /root/.ccr/ca-bundle.crt)

api() {
  local method="$1" path="$2" data="${3:-}"
  if [ -n "$data" ]; then
    curl "${CURL_OPTS[@]}" -X "$method" "$API$path" \
      -H "Authorization: Bearer $HCLOUD_TOKEN" \
      -H "Content-Type: application/json" \
      -d "$data"
  else
    curl "${CURL_OPTS[@]}" -X "$method" "$API$path" \
      -H "Authorization: Bearer $HCLOUD_TOKEN"
  fi
}

command -v jq >/dev/null || { echo "jq wird benötigt (apt install jq)"; exit 1; }
[ -n "${HCLOUD_TOKEN:-}" ] || { echo "HCLOUD_TOKEN fehlt"; exit 1; }
[ -f Caddyfile ] && [ -d site ] || { echo "Bitte aus dem deploy/-Ordner ausführen"; exit 1; }

echo "==> Token prüfen"
api GET /server_types >/dev/null || { echo "API nicht erreichbar oder Token ungültig"; exit 1; }

echo "==> Firewall anlegen (22, 80, 443)"
FW_ID=$(api GET "/firewalls?name=$NAME" | jq -r '.firewalls[0].id // empty')
if [ -z "$FW_ID" ]; then
  FW_ID=$(api POST /firewalls "$(jq -n --arg name "$NAME" '{
    name: $name,
    rules: [
      {direction:"in", protocol:"tcp", port:"22",  source_ips:["0.0.0.0/0","::/0"]},
      {direction:"in", protocol:"tcp", port:"80",  source_ips:["0.0.0.0/0","::/0"]},
      {direction:"in", protocol:"tcp", port:"443", source_ips:["0.0.0.0/0","::/0"]},
      {direction:"in", protocol:"udp", port:"443", source_ips:["0.0.0.0/0","::/0"]}
    ]}')" | jq -r '.firewall.id')
fi
echo "    Firewall-ID $FW_ID"

SSH_KEYS_JSON="[]"
if [ -f angelo_ssh_key.pub ]; then
  echo "==> SSH-Key hinterlegen"
  KEY_ID=$(api GET "/ssh_keys?name=$NAME" | jq -r '.ssh_keys[0].id // empty')
  if [ -z "$KEY_ID" ]; then
    KEY_ID=$(api POST /ssh_keys "$(jq -n --arg name "$NAME" --arg pk "$(cat angelo_ssh_key.pub)" \
      '{name:$name, public_key:$pk}')" | jq -r '.ssh_key.id')
  fi
  SSH_KEYS_JSON="[$KEY_ID]"
  echo "    Key-ID $KEY_ID"
else
  echo "==> Kein angelo_ssh_key.pub gefunden, Server wird ohne SSH-Key angelegt (Zugriff per Hetzner-Webkonsole)"
fi

echo "==> Site-Archiv einbetten"
PAYLOAD=$(tar czf - Caddyfile docker-compose.yml site | base64 -w0)

USER_DATA=$(cat <<CLOUDINIT
#cloud-config
package_update: true
package_upgrade: true
packages:
  - ufw
  - fail2ban
  - unattended-upgrades
  - docker.io
  - docker-compose-v2
write_files:
  - path: /etc/ssh/sshd_config.d/99-hardening.conf
    content: |
      PermitRootLogin prohibit-password
      PasswordAuthentication no
      KbdInteractiveAuthentication no
      X11Forwarding no
      MaxAuthTries 3
  - path: /etc/fail2ban/jail.local
    content: |
      [sshd]
      enabled = true
      maxretry = 4
      bantime = 1h
      findtime = 15m
  - path: /etc/apt/apt.conf.d/20auto-upgrades
    content: |
      APT::Periodic::Update-Package-Lists "1";
      APT::Periodic::Unattended-Upgrade "1";
  - path: /root/payload.b64
    content: $PAYLOAD
runcmd:
  - systemctl reload ssh || systemctl reload sshd
  - ufw default deny incoming
  - ufw default allow outgoing
  - ufw allow 22/tcp
  - ufw allow 80/tcp
  - ufw allow 443/tcp
  - ufw allow 443/udp
  - ufw --force enable
  - systemctl enable --now fail2ban
  - mkdir -p /opt/datingneustart
  - bash -c 'base64 -d /root/payload.b64 | tar xz -C /opt/datingneustart'
  - rm /root/payload.b64
  - systemctl enable --now docker
  - bash -c 'cd /opt/datingneustart && docker compose up -d'
CLOUDINIT
)

SIZE=$(printf %s "$USER_DATA" | wc -c)
echo "    cloud-init Größe ${SIZE} Bytes (Limit 32768)"
[ "$SIZE" -lt 32768 ] || { echo "cloud-init zu groß, Site-Dateien verkleinern"; exit 1; }

echo "==> Server anlegen ($SERVER_TYPE, $LOCATION, $IMAGE)"
EXISTING=$(api GET "/servers?name=$NAME" | jq -r '.servers[0].id // empty')
if [ -n "$EXISTING" ]; then
  echo "    Server '$NAME' existiert schon (ID $EXISTING), breche ab um nichts zu überschreiben."
  exit 1
fi
RESP=$(api POST /servers "$(jq -n \
  --arg name "$NAME" --arg type "$SERVER_TYPE" --arg loc "$LOCATION" --arg img "$IMAGE" \
  --arg ud "$USER_DATA" --argjson fw "$FW_ID" --argjson keys "$SSH_KEYS_JSON" '{
    name: $name, server_type: $type, location: $loc, image: $img,
    user_data: $ud, firewalls: [{firewall: $fw}], ssh_keys: $keys
  }')")
SERVER_ID=$(echo "$RESP" | jq -r '.server.id // empty')
[ -n "$SERVER_ID" ] || { echo "Fehler beim Anlegen:"; echo "$RESP" | jq .; exit 1; }
IPV4=$(echo "$RESP" | jq -r '.server.public_net.ipv4.ip')
IPV6=$(echo "$RESP" | jq -r '.server.public_net.ipv6.ip' | sed 's|/64$|1|')

echo
echo "Server läuft an. cloud-init braucht 2 bis 4 Minuten, danach ist die Seite auf der IP erreichbar."
echo
echo "Diese Records bei all-inkl (KAS -> Domain -> DNS-Einstellungen) setzen:"
echo
echo "  A     @    $IPV4"
echo "  AAAA  @    $IPV6"
echo "  A     www  $IPV4"
echo "  AAAA  www  $IPV6"
echo
echo "Sobald die Records greifen, holt Caddy automatisch das HTTPS-Zertifikat."
echo "Prüfen mit: curl -I https://datingneustart.de"
