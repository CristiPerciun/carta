// Controlla la versione appena costruita, in un Edge senza finestre che si finge un iPhone:
//   node tool/prova.mjs [cartella]        (se non la si dice, ../sv_home/quaderno-sv/app)
// L'app parte, sta dentro gli spazi del telefono, non chiede niente fuori nemmeno per un'emoji, e a server spento si
// riapre. Serve soprattutto dopo un aggiornamento di Flutter. Non tocca il servizio vero né i suoi dati.
import http from 'node:http';
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, extname, resolve } from 'node:path';

const cartella = resolve(process.argv[2] ?? join(import.meta.dirname, '../../sv_home/quaderno-sv/app'));
const edge = 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe';
const tipi = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json', '.png': 'image/png' };
const alto = 793, barraHome = 34; // iPhone 15 dalla schermata Home, sotto la barra di stato
const pausa = (ms) => new Promise((ok) => setTimeout(ok, ms));
let falliti = 0;
const verifica = (vero, cosa, extra = '') => { falliti += !vero; console.log(`${vero ? 'ok ' : 'NO '} ${cosa}${extra === '' ? '' : ': ' + extra}`); };

// Un server come quello vero: ogni file si ricontrolla con l'ETag. Le chiamate all'app rispondono che il servizio è fermo.
let byte = 0;
const server = http.createServer((q, r) => {
  const nome = decodeURIComponent(new URL(q.url, 'http://x').pathname).replace(/^\/quaderno\//, '') || 'index.html';
  const file = join(cartella, nome);
  if (nome.startsWith('/') || nome.startsWith('api') || !existsSync(file) || statSync(file).isDirectory()) return r.writeHead(nome.startsWith('api') ? 503 : 404).end();
  const corpo = readFileSync(file), ETag = `"${createHash('md5').update(corpo).digest('hex')}"`;
  const testa = { ETag, 'Cache-Control': 'no-cache', 'Content-Type': tipi[extname(file)] ?? 'application/octet-stream' };
  if (q.headers['if-none-match'] === ETag) return r.writeHead(304, testa).end();
  byte += corpo.length;
  r.writeHead(200, testa).end(corpo);
});
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const indirizzo = `http://localhost:${server.address().port}/quaderno/`;

const profilo = mkdtempSync(join(tmpdir(), 'quaderno-prova-'));
const browser = spawn(edge, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profilo}`, '--no-first-run', '--no-proxy-server',
  '--disable-background-networking', '--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE localhost , EXCLUDE 127.0.0.1', 'about:blank'], { stdio: 'ignore' });
const porta = join(profilo, 'DevToolsActivePort');
while (!existsSync(porta) || !readFileSync(porta, 'utf8').includes('\n')) await pausa(100);
const [p, via] = readFileSync(porta, 'utf8').split('\n');
const ws = new WebSocket(`ws://127.0.0.1:${p}${via}`);
await new Promise((ok) => { ws.onopen = ok; });
const attese = new Map(), fuori = new Set(), errori = [];
let n = 0, sessione;
ws.onmessage = ({ data }) => {
  const m = JSON.parse(data);
  if (m.id) return attese.get(m.id)(m);
  if (m.method === 'Network.requestWillBeSent' && !/^(data|blob):/.test(m.params.request.url) && !m.params.request.url.startsWith(new URL(indirizzo).origin)) fuori.add(m.params.request.url);
  if (m.method === 'Runtime.exceptionThrown') errori.push(m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text);
};
const manda = (method, params = {}) => new Promise((ok, no) => {
  attese.set(++n, (m) => (m.error ? no(new Error(`${method}: ${m.error.message}`)) : ok(m.result)));
  ws.send(JSON.stringify({ id: n, method, params, sessionId: sessione }));
});
const valuta = async (expression) => (await manda('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true })).result.value;
async function aspetta(cosa, secondi = 30) {
  for (const fine = Date.now() + secondi * 1000; Date.now() < fine; await pausa(100)) {
    const v = await Promise.race([valuta(cosa).catch(() => null), pausa(5000)]); // una pagina bloccata non risponde: non si aspetta lei
    if (v) return v;
  }
  return null;
}
const APERTA = 'window.primo && !document.getElementById("avvio") && Math.round(primo)';

try {
  const { targetId } = await manda('Target.createTarget', { url: 'about:blank' });
  ({ sessionId: sessione } = await manda('Target.attachToTarget', { targetId, flatten: true }));
  for (const d of ['Page', 'Runtime', 'Network']) await manda(d + '.enable');
  await manda('Emulation.setDeviceMetricsOverride', { width: 393, height: alto, deviceScaleFactor: 3, mobile: true });
  await manda('Emulation.setSafeAreaInsetsOverride', { insets: { bottom: barraHome } });
  await manda('Emulation.setUserAgentOverride', { userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 26_1 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148', platform: 'iPhone' });
  await manda('Page.addScriptToEvaluateOnNewDocument', { source: `
    Object.defineProperty(Navigator.prototype, 'vendor', { get: () => 'Apple Computer, Inc.' }); // Flutter prende le strade di Safari
    addEventListener('flutter-first-frame', () => { window.primo = performance.now(); });` });

  await manda('Page.navigate', { url: indirizzo });
  const uno = await aspetta(APERTA);
  verifica(uno, 'prima apertura', uno ? `${uno} ms, ${(byte / 1e6).toFixed(1)} MB` : await valuta('document.body.innerText'));
  const misure = await valuta(`(() => { const r = document.querySelector('flutter-view')?.getBoundingClientRect(); return r && [r.top, r.left, r.width, r.height].join(' '); })()`);
  verifica(misure === `0 0 393 ${alto - barraHome}`, 'l’app finisce sopra la barra Home', misure);
  verifica((await valuta(`document.querySelector('meta[name=viewport]').content`)).includes('viewport-fit=cover'), 'il viewport è quello della pagina');

  // Un campo dell'app, trovato con le etichette per chi non vede: Flutter le accende con un tocco nel centro esatto
  const [, , largo, lungo] = misure.split(' ');
  for (const type of ['mousePressed', 'mouseReleased']) await manda('Input.dispatchMouseEvent', { type, x: largo / 2, y: lungo / 2, button: 'left', clickCount: 1 });
  const campo = await aspetta(`!!document.querySelector('flt-semantics-host input, flt-semantics-host textarea')`, 5);
  if (campo) {
    await valuta(`document.querySelector('flt-semantics-host input, flt-semantics-host textarea').focus()`);
    await pausa(500);
    await manda('Input.insertText', { text: 'però 🍕 −3,50 € · 漢' });
    await pausa(3000);
  }
  verifica(fuori.size === 0, `nessuna richiesta fuori${campo ? ', nemmeno per un’emoji' : ' (nessun campo in cui provare un’emoji)'}`, [...fuori].join(', '));

  const depositi = await aspetta(`navigator.serviceWorker.getRegistration().then(async (r) => r?.active?.state === 'activated' && (await caches.open((await caches.keys())[0])).keys().then((k) => k.length))`);
  verifica(depositi, 'l’app è nel telefono', `${depositi} file`);
  server.close();
  server.closeAllConnections();
  await valuta('delete window.primo');
  await manda('Page.reload');
  const due = await aspetta(APERTA);
  verifica(due, 'a server spento si riapre', `${due} ms`);
  verifica(errori.length === 0, 'nessun errore', errori.join('\n'));
} finally {
  const chiuso = new Promise((ok) => browser.once('exit', ok));
  sessione = undefined;
  await manda('Browser.close').catch(() => {});
  await chiuso;
  server.close();
  rmSync(profilo, { recursive: true, force: true, maxRetries: 20, retryDelay: 200 });
}
process.exitCode = falliti ? 1 : 0;
