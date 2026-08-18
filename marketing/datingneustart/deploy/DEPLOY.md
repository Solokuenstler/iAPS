# datingneustart.de auf Hetzner deployen

Statische Seite, ein Docker-Container mit Caddy, automatisches HTTPS. Kein PHP, kein CMS, kein Panel. Das ist bewusst so, denn eine statische Seite bietet einem Angreifer fast nichts, worauf er sich schleichen könnte.

## 1. Server anlegen

1. In der Hetzner Cloud Console ein neues Projekt anlegen, z.B. „datingneustart".
2. Server erstellen. Empfehlung CX22 (2 vCPU, 4 GB, reicht locker), Standort Falkenstein oder Nürnberg, Image Ubuntu 24.04.
3. Beim Anlegen deinen **SSH-Key** hinterlegen. Keinen Passwort-Zugang verwenden.
4. Gleich in der Cloud Console eine **Hetzner Firewall** anlegen und dem Server zuweisen. Eingehend nur TCP 22, TCP 80, TCP 443 und UDP 443 erlauben. Das ist die zweite Verteidigungslinie zusätzlich zur ufw auf dem Server.

## 2. DNS setzen

Beim Registrar für datingneustart.de vier Records anlegen.

| Typ | Name | Wert |
|---|---|---|
| A | @ | IPv4 des Servers |
| AAAA | @ | IPv6 des Servers |
| A | www | IPv4 des Servers |
| AAAA | www | IPv6 des Servers |

Kurz warten, bis die Records auflösen (`dig datingneustart.de` prüfen). Caddy braucht das für die Zertifikate.

## 3. Server härten

```bash
ssh root@SERVER-IP
# setup-server.sh auf den Server kopieren (oder Inhalt einfügen), dann
bash setup-server.sh
```

Das Skript erledigt SSH-Härtung (nur Key, kein Root-Login), ufw, fail2ban, automatische Sicherheitsupdates und installiert Docker aus dem offiziellen Repo. Danach ist Root-Login zu, also **vor dem Ausloggen in einem zweiten Terminal testen**, dass `ssh deploy@SERVER-IP` funktioniert.

## 4. Seite deployen

```bash
# Lokal, aus dem Ordner mit diesem Paket
scp -r . deploy@SERVER-IP:~/datingneustart

ssh deploy@SERVER-IP
cd ~/datingneustart
docker compose up -d
```

Nach ein bis zwei Minuten ist https://datingneustart.de live, Zertifikat inklusive. Logs bei Bedarf mit `docker compose logs -f`.

## 5. Updates einspielen

Geänderte Dateien aus `site/` hochladen, fertig. Kein Neustart nötig, Caddy liefert direkt vom Volume.

```bash
scp site/index.html deploy@SERVER-IP:~/datingneustart/site/
```

Caddy und das Betriebssystem aktuell halten:

```bash
ssh deploy@SERVER-IP "cd ~/datingneustart && docker compose pull && docker compose up -d"
```

Das etwa monatlich ausführen. Betriebssystem-Sicherheitsupdates laufen automatisch.

## 6. Vor dem echten Livegang

- [ ] **Impressum** in `site/impressum.html` mit echten Daten füllen. Pflicht.
- [ ] **Datenschutzerklärung** in `site/datenschutz.html` per Generator (eRecht24 o.ä.) vollständig erstellen. Pflicht, sobald das Formular Daten sammelt.
- [ ] **Formular anbinden.** In `site/index.html` die `action` des Formulars durch die Formular-URL des E-Mail-Tools ersetzen (Brevo oder MailerLite, Double-Opt-in aktivieren, Kompass-PDF als Willkommensmail hinterlegen).
- [ ] **Google Fonts selbst hosten** (DSGVO). Die beiden Schriftfamilien Fraunces und Public Sans als woff2 herunterladen (z.B. über google-webfonts-helper), nach `site/fonts/` legen, den `<link>` auf fonts.googleapis.com im `<head>` durch lokale `@font-face`-Regeln ersetzen. Danach den Fonts-Abschnitt in der Datenschutzerklärung anpassen.
- [ ] **Kompass-PDF** nach `site/` legen, wenn es direkt verlinkt werden soll. Besser ist die Auslieferung nur per E-Mail, das hält die Warteliste als einzigen Weg zum PDF.

## 7. SEO-Start

- Seite in der **Google Search Console** anmelden (Domain-Property, Bestätigung per DNS-TXT-Record) und die Sitemap https://datingneustart.de/sitemap.xml einreichen.
- Sitemap und robots.txt liegen schon im Paket.
- Struktur für später ist vorbereitet. Blogartikel als weitere HTML-Dateien unter `site/` ablegen (z.B. `site/dating-nach-scheidung.html`), in die Sitemap eintragen, fertig. Longtail-Themen aus der Recherche, etwa „Dating nach Scheidung mit 45", „Erste Nachricht Online Dating" oder „Flirten neu lernen".
- Kurz-URLs wie /kompass sind im Caddyfile angelegt und lassen sich dort beliebig erweitern (/40plus, /nach-trennung, /profilcheck).

## 8. Sicherheits-Routine

Der Krypto-Miner vom letzten Mal kam mit hoher Wahrscheinlichkeit über Passwort-SSH, eine verwundbare Web-Anwendung oder ein offenes Panel. Alle drei Wege existieren in diesem Setup nicht mehr. Trotzdem einmal im Monat kurz prüfen:

```bash
docker ps                                # läuft genau ein Container (datingneustart)?
sudo fail2ban-client status sshd         # wie viele Angriffe wurden gebannt?
last -20                                 # nur eigene Logins sichtbar?
docker stats --no-stream                 # CPU nahe 0? Ein Miner würde hier 100% zeigen
```

Grundregeln. Nichts Zusätzliches auf dem Server installieren, keine Passwörter für SSH aktivieren, keine Ports zusätzlich öffnen, keine fremden Docker-Images starten. Der Server macht genau eine Sache.
