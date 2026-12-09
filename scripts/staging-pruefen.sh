#!/usr/bin/env bash
# Staging-Prüfung OHNE GitHub Actions (kostet nichts). Läuft in der Claude-Session,
# auf dem PC oder auf dem 1blu-VPS. Regel: siehe CLAUDE.md, Abschnitt "Staging-Regel".
#
#   bash scripts/staging-pruefen.sh                 prüft den aktuellen Stand
#   bash scripts/staging-pruefen.sh --uebernehmen   prüft Branch staging und schiebt ihn
#                                                   bei Grün nach main/master (nur vorwärts)
#
# Prüft: Node-Projekte (install, build, test), Python (Syntax, pytest),
# Webseiten (alle HTML-Seiten laden), dazu scripts/staging-check.sh falls vorhanden.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
WURZEL=$PWD
UEBERNEHMEN=0; [ "${1:-}" = "--uebernehmen" ] && UEBERNEHMEN=1
FEHLER=0
rot() { echo "ROT: $*"; FEHLER=1; }
gruppe() { echo; echo "=== $* ==="; }

if [ $UEBERNEHMEN = 1 ]; then
  [ "$(git rev-parse --abbrev-ref HEAD)" = staging ] || { echo "Erst 'git checkout staging'."; exit 1; }
  [ -z "$(git status --porcelain)" ] || { echo "Offene Änderungen: erst committen."; exit 1; }
  MAIN=$(git remote show origin 2>/dev/null | sed -n 's/.*HEAD branch: //p'); MAIN=${MAIN:-main}
  git fetch -q origin "$MAIN" staging || { echo "fetch fehlgeschlagen"; exit 1; }
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/staging)" ] || { echo "staging erst pushen (lokal != origin/staging)."; exit 1; }
  if ! git merge-base --is-ancestor "origin/$MAIN" HEAD; then
    echo "$MAIN enthält Änderungen, die in staging fehlen: 'git merge origin/$MAIN', pushen, erneut prüfen."
    echo "(Bei flachem Klon vorher: git fetch --deepen=200 origin $MAIN staging)"; exit 1
  fi
fi

# ---------- Node ----------
if find . -maxdepth 4 -name package.json -not -path '*/node_modules/*' | grep -q .; then
  command -v node >/dev/null || rot "node fehlt"
  mapfile -t roots < <(python3 - <<'PY'
import json, os
dirs = []
for base, subs, files in os.walk("."):
    subs[:] = [s for s in subs if s not in ("node_modules", ".git")]
    if base.count(os.sep) > 3: subs[:] = []; continue
    if "package.json" in files: dirs.append(os.path.normpath(base))
def ws(d):
    if os.path.exists(os.path.join(d, "pnpm-workspace.yaml")): return True
    try: return bool(json.load(open(os.path.join(d, "package.json"))).get("workspaces"))
    except Exception: return False
wsr = [d for d in dirs if ws(d)]
for d in sorted(dirs):
    if any(d != w and (w == "." or d.startswith(w + os.sep)) for w in wsr): continue
    print(d)
PY
)
  for dir in "${roots[@]}"; do
    [ -n "$dir" ] || continue
    gruppe "Node-Projekt $dir"
    cd "$WURZEL/$dir" || continue
    pmf=$(node -e "console.log((require('./package.json').packageManager||'').split('@')[0])" 2>/dev/null)
    if [ -f bun.lock ] || [ -f bun.lockb ] || [ "$pmf" = bun ]; then
      PM=bun; command -v bun >/dev/null || npm i -g bun >/dev/null 2>&1; bun install || rot "$dir: bun install"
    elif [ -f pnpm-lock.yaml ] || [ -f pnpm-workspace.yaml ] || [ "$pmf" = pnpm ]; then
      PM="npx --yes pnpm@10"; $PM config set strict-dep-builds false >/dev/null 2>&1
      $PM install --frozen-lockfile || $PM install --no-frozen-lockfile || rot "$dir: pnpm install"
    elif [ -f yarn.lock ] || [ "$pmf" = yarn ]; then
      PM="npx --yes yarn@1"; $PM install --frozen-lockfile || $PM install || rot "$dir: yarn install"
    else
      PM=npm; npm ci --no-audit --no-fund || npm install --no-audit --no-fund || rot "$dir: npm install"
    fi
    has() { node -e "const s=(require('./package.json').scripts||{})['$1']||''; process.exit(s && !/no test specified/.test(s) ? 0 : 1)"; }
    if has build; then $PM run build || rot "$dir: build"; fi
    if has test; then
      if ! CI=true $PM run test 2>&1 | tee /tmp/staging-test.log; then
        grep -qiE 'no test files found|no tests found|no test suites found' /tmp/staging-test.log \
          && echo "Hinweis: $dir hat noch keine Tests" || rot "$dir: Tests"
      fi
    fi
    if has lint; then $PM run lint || echo "Hinweis: Lint in $dir meldet Fehler (blockiert nicht)"; fi
  done
  cd "$WURZEL"
fi

# ---------- Python ----------
if find . -name '*.py' -not -path '*/node_modules/*' -not -path '*/.venv/*' -not -path '*/venv/*' | grep -q .; then
  gruppe "Python: Syntax"
  python3 -m compileall -q -x '(node_modules|\.venv|venv|site-packages)' . >/dev/null || rot "Python-Syntaxfehler (python3 -m compileall -q . zeigt sie)"
  mapfile -t projekte < <(python3 - <<'PY'
import os
marker = ("pyproject.toml", "setup.py", "setup.cfg", "pytest.ini", "requirements.txt")
kand = [x for x in sorted(os.listdir(".")) if os.path.isdir(x) and not x.startswith(".") and x != "node_modules"]
sub = ["./" + d for d in kand if any(os.path.exists(os.path.join(d, m)) for m in marker) and os.path.isdir(os.path.join(d, "tests"))]
root = any(os.path.isdir(t) for t in ("tests", "test")) or any(f.startswith("test_") and f.endswith(".py") for f in os.listdir("."))
print("\n".join(["."] if root else sub))
PY
)
  if [ -n "${projekte[*]}" ]; then
    VENV="${TMPDIR:-/tmp}/staging-venv-$(basename "$WURZEL")"
    [ -x "$VENV/bin/python" ] || python3 -m venv "$VENV"
    PY="$VENV/bin/python"; "$PY" -m pip install -q pytest
    for d in "${projekte[@]}"; do
      [ -n "$d" ] || continue
      gruppe "Python-Tests in $d"
      cd "$WURZEL/$d" || continue
      for f in $(find . -maxdepth 2 -name 'requirements*.txt' -not -path '*/node_modules/*'); do
        "$PY" -m pip install -q -r "$f" || echo "Hinweis: $f liess sich nicht ganz installieren"
      done
      if [ -f pyproject.toml ] || [ -f setup.py ]; then "$PY" -m pip install -q -e ".[dev,test]" 2>/dev/null || "$PY" -m pip install -q -e . || true; fi
      ziel=""; [ "$d" != "." ] && ziel=tests
      "$PY" -m pytest -q $ziel; rc=$?
      [ $rc -eq 5 ] && rc=0
      [ $rc -eq 0 ] || rot "Python-Tests in $d"
      cd "$WURZEL"
    done
  fi
fi

# ---------- Webseiten ----------
for d in dist build out public _site site .; do
  [ -f "$d/index.html" ] || continue
  gruppe "Seiten laden aus $d"
  PORT=$(python3 -c "import socket;s=socket.socket();s.bind(('',0));print(s.getsockname()[1])")
  (cd "$d" && exec python3 -m http.server "$PORT" >/dev/null 2>&1) & SRV=$!
  sleep 2
  n=0
  while IFS= read -r f; do
    rel=${f#./}; c=$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$PORT/$rel")
    n=$((n+1)); [ "$c" = 200 ] || rot "$rel lädt nicht ($c)"
  done < <(cd "$d" && find . -maxdepth 3 -name '*.html' -not -path '*/node_modules/*' | head -50)
  kill $SRV 2>/dev/null; echo "$n Seiten geprüft."
  break
done

# ---------- Repo-eigene Prüfung ----------
if [ -f scripts/staging-check.sh ]; then gruppe "scripts/staging-check.sh"; bash scripts/staging-check.sh || rot "staging-check.sh"; fi

echo
if [ $FEHLER = 0 ]; then
  echo "GRÜN: alles bestanden."
  if [ $UEBERNEHMEN = 1 ]; then
    git push origin "HEAD:$MAIN" && echo "staging wurde nach $MAIN übernommen (Vercel/1blu liefern von dort aus)."
  fi
  exit 0
fi
echo "ROT: nicht übernehmen. Fehler beheben und erneut prüfen."
exit 1
