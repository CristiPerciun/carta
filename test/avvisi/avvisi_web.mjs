// La parte degli avvisi che sta fuori da Flutter: web/sw.js, che li mostra e li apre, e web/index.html, che porta la
// pagina al posto giusto. Gira in Node con un browser finto: la chiama avvisi_web_test.dart, o da sola
//   node test/avvisi/avvisi_web.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const web = new URL('../../web/', import.meta.url);
const sw = readFileSync(new URL('sw.js', web), 'utf8');
const pagina = readFileSync(new URL('index.html', web), 'utf8');

/// sw.js in funzione, con le finestre che dice [finestre] e l'orologio che dice [ora].
function servizio(finestre = [], ora = () => 0) {
  const ascolti = {}, mostrati = [], aperte = [];
  const self = {
    location: new URL('https://casa.test/carta/sw.js'),
    addEventListener: (tipo, f) => { (ascolti[tipo] ??= []).push(f); },
    registration: { showNotification: async (titolo, opzioni) => { mostrati.push({ titolo, ...opzioni }); } },
    clients: { matchAll: async () => [...finestre], openWindow: async (dove) => { aperte.push(dove); } },
  };
  // senza file da conservare, quello che riguarda le versioni finisce subito
  const caches = { open: async () => ({ keys: async () => [] }), keys: async () => [] };
  vm.runInNewContext(sw, { self, URL, caches, Date: { now: ora }, fetch: () => assert.fail('niente rete') });
  const succede = async (tipo, evento) => {
    const attese = [];
    for (const f of ascolti[tipo]) f({ ...evento, waitUntil: (p) => attese.push(p) });
    assert.ok(attese.length, `${tipo}: senza waitUntil il browser può fermarlo a metà`);
    await Promise.all(attese);
  };
  return {
    mostrati, aperte,
    arriva: (dati) => succede('push', { data: { json: () => JSON.parse(dati) } }),
    vuoto: () => succede('push', { data: null }),
    async tocca(avviso) {
      let chiuso = false;
      await succede('notificationclick', { notification: { data: avviso.data, close: () => { chiuso = true; } } });
      assert.ok(chiuso, 'toccato, se ne va');
    },
    /// Una pagina appena partita dice la sua versione, come fa web/index.html.
    saluta: (pagina) => succede('message', { data: 'prova', source: pagina }),
  };
}

/// Una finestra del browser, che si ricorda che cosa le si dice.
function finestra(url, id = url) {
  const f = { id, url: 'https://casa.test' + url, fatto: [], postMessage: (m) => f.fatto.push(m), focus: async () => { f.fatto.push('davanti'); } };
  return f;
}

/// L'ultimo script di index.html, quello delle versioni, dentro una pagina finta aperta alla versione «uno».
function aperta({ occupata = false, ricorda = new Map() } = {}) {
  const script = [...pagina.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1]).find((s) => s.includes('Le versioni nuove'));
  const messaggi = [], stato = { ricariche: 0, hash: '#/nuova' };
  const finto = () => ({ addEventListener() {} });
  const window = { ...finto(), cartaOccupata: occupata };
  vm.runInNewContext(script, {
    VERSIONE: 'uno', window, Date, setInterval() {}, setTimeout() {}, document: { ...finto(), hidden: false },
    navigator: { serviceWorker: {
      controller: { postMessage() {} }, register: async () => ({ update: async () => {} }),
      addEventListener: (tipo, f) => { if (tipo === 'message') messaggi.push(f); },
    } },
    // Quello che resta finché la scheda è aperta, anche ricaricando
    sessionStorage: ricorda && { getItem: (k) => ricorda.get(k) ?? null, setItem: (k, v) => ricorda.set(k, v) },
    location: { reload: () => { stato.ricariche++; }, get hash() { return stato.hash; }, set hash(v) { stato.hash = '#' + v; } },
  });
  return { stato, riceve: (data) => messaggi.forEach((f) => f({ data })) };
}

const piastrelle = { titolo: 'Piastrelle', testo: 'Si possono rendere fino al 22 gennaio', pagina: '/scontrino/p/spesa', chiave: 'reso:p:2027-01-22' };
const prove = {
  async 'un avviso si mostra con il suo titolo, il testo e l’icona'() {
    const s = servizio();
    await s.arriva(JSON.stringify(piastrelle));
    assert.deepEqual({ ...s.mostrati[0] }, {
      titolo: 'Piastrelle', body: piastrelle.testo, tag: piastrelle.chiave, icon: '/carta/icone/192.png', data: piastrelle.pagina,
    });
  },
  async 'N5 · lo stesso avviso arrivato due volte resta uno, due diversi restano due'() {
    const s = servizio();
    for (const a of [piastrelle, piastrelle, { ...piastrelle, chiave: 'reso:q:2027-01-22' }]) await s.arriva(JSON.stringify(a));
    assert.deepEqual(s.mostrati.map((m) => m.tag), ['reso:p:2027-01-22', 'reso:p:2027-01-22', 'reso:q:2027-01-22']);
  },
  async 'vuoto o rovinato si mostra lo stesso: se no iPhone toglie il permesso'() {
    const s = servizio();
    await s.vuoto();
    for (const dati of ['{', 'null', '"ciao"', '{}', '[]']) await s.arriva(dati);
    assert.equal(s.mostrati.length, 6);
    for (const m of s.mostrati) assert.ok(m.titolo && m.body);
  },
  async 'N6 · ad app chiusa si apre sulla pagina giusta'() {
    const s = servizio([finestra('/casa/'), finestra('/carta/api/health')]);
    await s.tocca({ data: '/ricorrenti?scrivi=luce' });
    assert.deepEqual(s.aperte, ['/carta/#/ricorrenti?scrivi=luce']);
    await s.tocca({ data: undefined });
    assert.deepEqual(s.aperte[1], '/carta/#/');
  },
  async 'N6 · se è già aperta le si dice dove andare e la si porta davanti, senza aprirne un’altra'() {
    const casa = finestra('/casa/'), app = finestra('/carta/#/nuova');
    const s = servizio([casa, app]);
    await s.tocca({ data: '/ricorrenti' });
    assert.deepEqual(app.fatto.map((m) => m.pagina ?? m), ['/ricorrenti', 'davanti']);
    assert.deepEqual([casa.fatto, s.aperte], [[], []]);
  },
  async 'N6 · a una pagina nata da un avviso si ridice dove andare, una volta: iPhone può averla aperta dalla prima'() {
    const app = finestra('/carta/', 'nuova'), altra = finestra('/carta/', 'altra'), s = servizio([]);
    await s.saluta(app);
    assert.deepEqual(app.fatto, [], 'aperta dalla sua icona va dove vuole');
    await s.tocca({ data: '/ricorrenti' });
    for (const p of [app, app, altra]) await s.saluta(p);
    assert.deepEqual([app.fatto.map((m) => m.pagina), altra.fatto], [['/ricorrenti'], []]);
  },
  async 'N6 · se tornando davanti si ricarica per passare a una versione nuova, glielo si ridice'() {
    const prima = finestra('/carta/#/', 'prima'), dopo = finestra('/carta/#/', 'dopo'), s = servizio([prima]);
    await s.tocca({ data: '/ricorrenti' });
    await s.saluta(dopo);
    assert.deepEqual(dopo.fatto.map((m) => m.pagina), ['/ricorrenti']);
  },
  async 'N6 · a quella che era già aperta non si dice due volte, e dopo un po’ non si dice più'() {
    const app = finestra('/carta/#/', 'aperta'), s = servizio([app]);
    await s.tocca({ data: '/ricorrenti' });
    await s.saluta(app);
    assert.equal(app.fatto.filter((m) => m.pagina).length, 1);
    let adesso = 0;
    const tardi = finestra('/carta/', 'tardi'), lento = servizio([], () => adesso);
    await lento.tocca({ data: '/ricorrenti' });
    adesso = 20000;
    await lento.saluta(tardi);
    assert.deepEqual(tardi.fatto, []);
  },
  async 'N6 · la pagina cambia indirizzo e non si ricarica, nemmeno se nessuno la sta usando'() {
    for (const occupata of [false, true]) {
      const p = aperta({ occupata });
      p.riceve({ pagina: '/scontrino/a' });
      assert.deepEqual(p.stato, { ricariche: 0, hash: '#/scontrino/a' });
    }
  },
  async 'le versioni si riconoscono come prima: la stessa non fa niente, un’altra ricarica, ma non se si sta scrivendo'() {
    const uguale = aperta();
    uguale.riceve('uno');
    assert.equal(uguale.stato.ricariche, 0);
    const altra = aperta();
    altra.riceve('due');
    assert.equal(altra.stato.ricariche, 1);
    const occupata = aperta({ occupata: true });
    occupata.riceve('due');
    assert.equal(occupata.stato.ricariche, 0);
  },
  async 'S8 · per ogni versione si ricarica una volta sola: se torna quella di prima non si gira a vuoto'() {
    const ricorda = new Map();
    const ricariche = ['due', 'due', 'tre'].map((versione) => {
      const p = aperta({ ricorda });
      p.riceve(versione);
      return p.stato.ricariche;
    });
    assert.deepEqual(ricariche, [1, 0, 1]);
    const senzaMemoria = aperta({ ricorda: null });
    senzaMemoria.riceve('due');
    assert.equal(senzaMemoria.stato.ricariche, 0, 'dove non si può ricordare si aspetta la prossima apertura');
  },
};

for (const [nome, prova] of Object.entries(prove)) {
  try { await prova(); console.log(`ok  ${nome}`); } catch (e) { console.log(`NO  ${nome}\n${e.stack}`); process.exitCode = 1; }
}
