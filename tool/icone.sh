#!/bin/bash
# Rifà le icone dell'app da tool/icona.svg, con Edge senza finestre:  bash tool/icone.sh
# Serve solo quando cambia il disegno. Su iPhone l'icona si legge quando si aggiunge l'app alla Home: per vedere quella
# nuova l'app va tolta e rimessa.
set -euo pipefail
cd "$(dirname "$0")/.."
edge="/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"
lavoro=$(mktemp -d)
trap 'rm -rf "$lavoro" 2>/dev/null || true' EXIT
mkdir -p web/icone

# disegna <nome> <pixel> <stile del disegno>
disegna() {
  echo "<body style='margin:0;background:$4'><div style='width:$2px;height:$2px;overflow:hidden;$3'>$(cat tool/icona.svg)</div>" > "$lavoro/$1.html"
  "$edge" --headless=new --user-data-dir="$(cygpath -m "$lavoro/profilo")" --no-first-run --hide-scrollbars \
    --force-device-scale-factor=1 --default-background-color=00000000 --window-size="$2,$2" \
    --screenshot="$(cygpath -m "$PWD/web/icone/$1.png")" "file:///$(cygpath -m "$lavoro/$1.html")" 2>/dev/null
  [ -s "web/icone/$1.png" ] || { echo "Edge non ha fatto $1.png" >&2; exit 1; }
}

rm -f web/icone/*.png
disegna 192 192 "border-radius:22%" transparent
disegna 512 512 "border-radius:22%" transparent
disegna favicon 48 "border-radius:22%" transparent
disegna apple-180 180 "" "#141311" # gli angoli li arrotonda iOS
# Android taglia l'icona a modo suo: il segno sta nel cerchio centrale e lo sfondo arriva ai bordi
disegna maschera-192 192 "transform:scale(.8)" "#141311"
disegna maschera-512 512 "transform:scale(.8)" "#141311"
ls -l web/icone
