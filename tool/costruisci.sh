#!/bin/bash
# Compila l'app in build/web e la copia in ../sv_home/quaderno-sv/app, la cartella che serve il Raspberry. In Git Bash:
#   bash tool/costruisci.sh
#
# Rispetto a quello che esce da Flutter:
# - resta solo quello che l'app carica davvero;
# - i file vanno in due cartelle con l'impronta del contenuto nel nome, codice-… e motore-…: così lo stesso indirizzo
#   vuol dire sempre lo stesso file, e due versioni non si possono mescolare;
# - index.html riceve la versione e i nomi delle due cartelle, sw.js la versione e l'elenco dei file con le impronte.
set -euo pipefail
cd "$(dirname "$0")/.."
compilata=$PWD/build/web
destinazione=$PWD/../sv_home/quaderno-sv/app   # il servizio sta nel repository sv_home, accanto a questo

ferma() { echo "Costruzione ferma: $1" >&2; exit 1; }
[ -d "$(dirname "$destinazione")" ] || ferma "accanto a questa cartella non c'è sv_home/quaderno-sv, il servizio"

rm -rf "$compilata"
# MSYS_NO_PATHCONV: se no Git Bash trasforma /quaderno/ in C:/Program Files/Git/quaderno/.
# --no-web-resources-cdn: il motore e il carattere di riserva (Roboto) vengono da qui e non da Google.
MSYS_NO_PATHCONV=1 flutter build web --release --base-href /quaderno/ --no-web-resources-cdn --no-wasm-dry-run

cd "$compilata"
grep -q '<base href="/quaderno/">' index.html || ferma "in index.html il base href non è /quaderno/"

# Di motori Flutter ne copia sei. index.html chiede sempre canvaskit/canvaskit.* (canvasKitVariant: 'full') e avvia
# l'app da sé, quindi il resto non lo carica nessuno. flutter_service_worker.js poi va tolto per forza: si
# registrerebbe al posto del nostro.
rm -rf canvaskit/chromium canvaskit/webparagraph canvaskit/skwasm* canvaskit/wimp*
rm -f flutter.js flutter_bootstrap.js flutter_service_worker.js version.json .last_build_id
find . -name '*.symbols' -delete
motori=$(ls canvaskit | tr '\n' ' ')
[ "$motori" = "canvaskit.js canvaskit.wasm " ] || ferma "in canvaskit/ mi aspettavo canvaskit.js e canvaskit.wasm, c'è: $motori"
for f in index.html sw.js manifest.json main.dart.js canvaskit/canvaskit.js canvaskit/canvaskit.wasm \
  assets/FontManifest.json assets/AssetManifest.bin.json $(grep -oh 'icone/[a-z0-9-]*\.png' index.html manifest.json); do
  [ -s "$f" ] || ferma "manca $f"
done

impronta() { (cd "$1" && find . -type f | LC_ALL=C sort | xargs -d '\n' sha256sum | sha256sum | cut -c1-12); }
mkdir codice
mv main.dart.js* assets codice/
codice=codice-$(impronta codice)
motore=motore-$(impronta canvaskit)
mv codice "$codice"
mv canvaskit "$motore"

versione=$(date +%Y%m%d-%H%M%S)
sed -i "s|^    var VERSIONE = 'prova', .*|    var VERSIONE = '$versione', CODICE = '$codice/', MOTORE = '$motore/';|" index.html
grep -q "VERSIONE = '$versione'" index.html || ferma "la versione non è entrata in index.html"

# Le licenze (NOTICES, più di 1 MB) restano sul server ma non vanno nel telefono: l'app non le apre
elenco=$({ echo index.html; find "$codice" "$motore" -type f ! -name NOTICES | LC_ALL=C sort; } | while IFS= read -r f; do
  echo "  '$f': 'sha256-$(openssl dgst -sha256 -binary "$f" | openssl base64 -A)',"
done)
printf 'const FILE = {\n%s\n};\n' "$elenco" > ../elenco.txt
sed -i -e "s|^const VERSIONE = 'prova';|const VERSIONE = '$versione';|" \
  -e '/^const FILE = {};/{r ../elenco.txt' -e 'd}' sw.js
grep -q "^const VERSIONE = '$versione';" sw.js || ferma "la versione non è entrata in sw.js"
grep -q "^  '$motore/canvaskit.wasm': 'sha256-" sw.js || ferma "l'elenco dei file non è entrato in sw.js"

# Se git cambiasse gli a capo le impronte non tornerebbero più, e nessun telefono installerebbe la versione
echo '* -text' > .gitattributes

rm -rf "$destinazione"
cp -r "$compilata" "$destinazione"
peso=$(du -cb index.html "$codice" "$motore" --exclude=NOTICES | tail -1 | cut -f1)
echo "Versione $versione in sv_home/quaderno-sv/app: $(grep -c "'sha256-" sw.js) file da tenere nel telefono, $((peso / 1000)) KB"
