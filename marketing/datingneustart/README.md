# Projekt Neustart 40+ (datingneustart.de)

Dating-Neustart nach der Trennung für Männer 40+. Onlinekurs, Verkauf über Digistore24. Dieser Ordner ist der komplette Arbeitsstand, damit jede Session (auch eine frische) sofort weiterarbeiten kann.

## Struktur

- `deploy/` Hetzner-Deployment. Website (`site/`), Caddy + Docker (`Caddyfile`, `docker-compose.yml`), Server-Härtung (`setup-server.sh`), API-Vollautomatik (`deploy-hetzner.sh`), Anleitung (`DEPLOY.md`), fertiger Lead-Magnet (`Der-Neustart-Kompass.pdf`).
- `content/` Quelldateien. Kompass-HTML (WeasyPrint-Quelle für das PDF, braucht `fonts/`), Landingpage-Artefakt, Mailsequenz (5 Willkommens-Mails), Marktrecherche-Konzept.

## Status (Stand 18.08.2026)

- [x] Marktrecherche (4 Agenten), Konzept, Lead-Magnet-PDF, Landingpage, Mailsequenz
- [x] Domain datingneustart.de registriert (DNS bei all-inkl, Records setzt Angelo manuell)
- [ ] Netzwerk-Policy der Claude-Umgebung erweitern (api.hetzner.cloud, dns.hetzner.com, angelonearth.de), dann Hetzner-API-Token in den Chat
- [ ] `deploy/deploy-hetzner.sh` ausführen (legt Firewall + Server an, cloud-init macht Härtung, Docker und Livegang selbst)
- [ ] Impressum von angelonearth.de übernehmen (`site/impressum.html`, `site/datenschutz.html`)
- [ ] E-Mail-Tool anbinden (Formular-`action` in `site/index.html`), Kompass-PDF als Willkommensmail
- [ ] Google Fonts auf Selbst-Hosting umstellen (DSGVO), Schritt steht in `DEPLOY.md`
- [ ] Validierung. Go bei 50 Eintragungen, davon 10 bestätigte Problem-Antworten und 5 ernsthafte Kaufinteressen (149 bis 249 Euro)

## Eckdaten

Produkt „Neustart 40+", sechs Module plus 30-Tage-Umsetzungsplan, Launchpreis 249 Euro, Tripwire 27 Euro, Digistore24 als Reseller, Affiliates 50 Prozent aufs Frontend. Werbung: organisch starten, Dating ist bei Meta und Google eine eingeschränkte Kategorie. FernUSG vor Launch anwaltlich prüfen. Notion-Hub: „Neustart 40+ · Projekt-Hub".
