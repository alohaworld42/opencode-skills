# CLAUDE.md – opencode-skills

## Staging-Regel (gilt für JEDE Session, ohne Ausnahme)

Jo prüft keine Pull Requests. Code geht nur über den Branch `staging` live.

1. Arbeiten auf einem eigenen Branch, selbst testen (Build, Tests, Seite ansehen).
2. Dann in `staging` mergen und `staging` pushen. Nicht direkt auf main/master pushen, keine PRs zur Prüfung an Jo.
3. Die GitHub Action **Staging-Prüfung** (`.github/workflows/staging.yml`) baut, testet und lädt die Seiten. Nur wenn alles grün ist, übernimmt sie `staging` automatisch in main/master.
4. Ergebnis selbst nachsehen: `gh api "repos/{owner}/{repo}/actions/runs?branch=staging&per_page=1" --jq '.workflow_runs[0] | {status, conclusion, html_url}'`. Bei Rot selbst reparieren und erneut auf `staging` pushen.
5. Meldet die Action, dass main weiter ist als staging: erst main in staging mergen, dann erneut pushen.
6. Repo-eigene Zusatzprüfungen gehören in `scripts/staging-check.sh` (wird automatisch ausgeführt).
7. An Jo nur melden, was live ist (mit Adresse), nicht was zu prüfen wäre.
