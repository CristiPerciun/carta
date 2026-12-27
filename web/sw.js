// Conserva l'app nel telefono: così si apre subito, anche senza rete o con il Raspberry spento.
//
// Ogni versione ha il suo deposito, intero, e i file stanno in cartelle con l'impronta nel nome (codice-…, motore-…): lo
// stesso indirizzo vuol dire sempre lo stesso contenuto. Così una versione nuova può entrare in servizio appena è
// completa: chi apre l'app da quel momento trova lei, e una pagina già aperta continua con i file della sua finché non
// si ricarica. Quando, lo decide la pagina (web/index.html).

// Queste due le scrive tool/costruisci.sh. FILE: nome → impronta di ogni file che serve all'app.
const VERSIONE = 'prova';
const FILE = {};

const BASE = new URL('./', self.location).pathname; // /carta/
const DEPOSITO = 'carta-' + VERSIONE; // l'altra app dello stesso indirizzo (/casa/) può averne di suoi

// Finché manca anche un solo file la versione non si installa, e resta in servizio quella di prima.
self.addEventListener('install', (e) => e.waitUntil(scarica().then(() => self.skipWaiting())));

async function scarica() {
  const deposito = await caches.open(DEPOSITO);
  // Un file che non arriva non ferma gli altri: quelli arrivati restano, e la prossima volta si riprende da lì
  await Promise.allSettled(Object.entries(FILE).map(async ([nome, impronta]) => {
    const indirizzo = BASE + encodeURI(nome);
    if (await deposito.match(indirizzo)) return;
    // Il motore pesa 7 MB e cambia di rado: se una versione di prima ce l'ha già, si copia da lì
    const giaQui = nome !== 'index.html' && await caches.match(indirizzo);
    const file = giaQui || await fetch(indirizzo, { cache: 'no-cache', integrity: impronta });
    if (!file.ok) throw new Error(`${nome}: ${file.status}`);
    await deposito.put(indirizzo, file);
  }));
  // Si riapre e si conta: se manca qualcosa, o se il deposito è stato tolto nel frattempo, la versione non è pronta
  const mancano = Object.keys(FILE).length - (await (await caches.open(DEPOSITO)).keys()).length;
  if (mancano) throw new Error(`versione ${VERSIONE}: mancano ${mancano} file`);
}

// In servizio: prende con sé tutte le pagine aperte e dice a ognuna che versione è.
self.addEventListener('activate', (e) => e.waitUntil((async () => {
  await self.clients.claim();
  for (const pagina of await self.clients.matchAll({ type: 'window' })) pagina.postMessage(VERSIONE);
})()));

// Una pagina dice la sua versione. Se è questa: il deposito dev'essere intero, e quelli vecchi forse non servono più.
// Se è un'altra, è rimasta indietro e non lo sa.
self.addEventListener('message', (e) => {
  if (e.data === VERSIONE) e.waitUntil(scarica().then(pulisci));
  else e.source.postMessage(VERSIONE);
});

// I depositi delle altre versioni si buttano quando non li usa nessuno: né un'altra pagina, che potrebbe essere rimasta
// indietro, né una versione nuova che sta arrivando.
async function pulisci() {
  const depositi = await caches.keys(); // prima dei controlli: uno nato dopo non è in elenco
  const pagine = await self.clients.matchAll({ type: 'window' });
  if (pagine.length > 1 || self.registration.installing || self.registration.waiting) return;
  for (const nome of depositi) if (nome.startsWith('carta-') && nome !== DEPOSITO) await caches.delete(nome);
}

// Un avviso del servizio: {titolo, testo, pagina, chiave}. Si mostra sempre qualcosa, anche se è arrivato rovinato: iPhone
// toglie il permesso a chi riceve un avviso e non lo fa vedere.
self.addEventListener('push', (e) => {
  let avviso = {};
  try { avviso = Object(e.data.json()); } catch { /* vuoto, o non è JSON */ }
  e.waitUntil(self.registration.showNotification(avviso.titolo || 'Carta', {
    body: avviso.testo || 'C’è qualcosa che ti aspetta.',
    tag: avviso.chiave, // lo stesso avviso arrivato due volte resta uno
    icon: BASE + 'icone/192.png',
    data: avviso.pagina,
  }));
});

self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  e.waitUntil(vai(e.notification.data || '/'));
});

// L'ultimo avviso toccato: dove porta, a quale pagina lo si è già detto, e quando.
let toccato = null;

// Se l'app è già aperta le si dice solo dove andare (web/index.html): ricaricarla farebbe perdere quello che si scrive.
async function vai(pagina) {
  const app = (await self.clients.matchAll({ type: 'window', includeUncontrolled: true }))
    .find((p) => new URL(p.url).pathname === BASE);
  toccato = { pagina, chi: app && app.id, quando: Date.now() };
  if (!app) return self.clients.openWindow(BASE + '#' + pagina);
  app.postMessage({ pagina });
  await app.focus();
}

// Una pagina appena partita saluta. Se è un avviso che l'ha aperta, o se tornando davanti si è ricaricata per passare a una
// versione nuova, può essere rimasta all'indirizzo sbagliato: le si dice quello giusto.
self.addEventListener('message', (e) => {
  if (!toccato || e.source.id === toccato.chi) return;
  if (Date.now() - toccato.quando < 15000) e.source.postMessage({ pagina: toccato.pagina });
  toccato = null;
});

self.addEventListener('fetch', (e) => {
  const { method, mode, url } = e.request;
  const { origin, pathname } = new URL(url);
  // Le chiamate al server e tutto quello che non è di quest'app vanno in rete come se qui non ci fosse nessuno
  if (method !== 'GET' || origin !== self.location.origin || !pathname.startsWith(BASE)) return;
  const nome = pathname.slice(BASE.length);
  if (/^api(\/|$)/.test(nome)) return;
  if (mode === 'navigate') e.respondWith(prendi(BASE + 'index.html', e.request, DEPOSITO));
  else if (/^(codice|motore)-/.test(nome)) e.respondWith(prendi(pathname, e.request));
});

// Se un file manca dal deposito si chiede al server: l'impronta nell'indirizzo garantisce che sia quello giusto.
async function prendi(indirizzo, richiesta, cacheName) {
  return await caches.match(indirizzo, { cacheName, ignoreVary: true }) || fetch(richiesta);
}
