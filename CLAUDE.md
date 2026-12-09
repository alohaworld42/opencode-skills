# CLAUDE.md – opencode-skills

## Staging-Regel (gilt für JEDE Session, ohne Ausnahme)

Jo prüft keine Pull Requests und will **keine Kosten**: keine GitHub Actions benutzen oder anlegen (Minuten kosten Geld). Geprüft wird lokal, ausgeliefert wird über 1blu bzw. die kostenlosen Hoster (z. B. Vercel), die direkt vom Branch bauen.

1. Auf einem eigenen Branch arbeiten. Prüfen: `bash scripts/staging-pruefen.sh` (baut, testet, lädt alle Seiten). Bei Rot selbst reparieren.
2. Grün: in `staging` mergen und `staging` pushen. Ist main/master weiter als staging, erst `git merge origin/<main>` in staging.
3. Auf `staging` erneut: `bash scripts/staging-pruefen.sh --uebernehmen`. Nur bei Grün schiebt das Skript `staging` nach main/master (nur vorwärts, nie Force-Push).
4. Nie direkt auf main/master pushen, keine PRs zur Prüfung an Jo, keine Workflows unter `.github/workflows/` anstoßen oder neu anlegen.
5. Repo-eigene Zusatzprüfungen gehören in `scripts/staging-check.sh` (das Prüfskript führt sie mit aus).
6. An Jo nur melden, was live ist (mit Adresse), nicht was zu prüfen wäre.
