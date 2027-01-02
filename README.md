# Carta, l'app

L'app di **Carta**: spese, progetti di casa, scontrini e garanzie. È un'app web in Flutter: si apre da https://<dominio>/carta/, si aggiunge alla schermata Home dell'iPhone e si usa anche dal PC. La serve il Raspberry, ma dopo la prima apertura sta nel telefono: si apre subito, anche senza rete o a Raspberry spento.

Qui c'è tutta l'app, sorgenti e versione compilata. Il servizio che tiene i dati è `carta-sv`, nel repository privato `sv_home`. Per provarli insieme sul PC i due repository vanno tenuti uno accanto all'altro.

```
WorkSpace/
├─ carta/                   questa app
└─ sv_home/carta-sv/        il servizio: API.md è il contratto tra i due
```

## Cartelle

```
carta/
├─ lib/               una cartella per argomento: spese, mese, anno, scontrini, progetti, garanzie, ricorrenti, cerca, avvisi,
│                     accesso, profilo; comune/ è di tutti
├─ test/
├─ assets/fonts/      i caratteri, dentro l'app: senza rete devono esserci
├─ compilata/        la versione pronta, quella che serve il Raspberry: la fa tool/costruisci.sh, a mano non si tocca
├─ web/
│  ├─ index.html      la pagina attorno all'app: avvio, spazi dell'iPhone, quando passare a una versione nuova
│  ├─ sw.js           conserva l'app nel telefono, scarica le versioni nuove e mostra gli avvisi
│  └─ icone/          fatte da tool/icona.svg
└─ tool/
   ├─ costruisci.sh   compila e prepara la versione per il Raspberry
   ├─ prova.mjs       controlla la versione appena costruita, in un Edge senza finestre
   ├─ icone.sh        rifà le icone
   └─ icona.svg       il disegno, per ora provvisorio
```

## Provarla sul PC

In Git Bash, da questa cartella:

```bash
bash tool/costruisci.sh
../sv_home/carta-sv/.venv/Scripts/python ../sv_home/carta-sv/tools/dev_server.py
```

Poi apri http://127.0.0.1:8768/carta/. Con `flutter run -d chrome` l'app si apre senza la parte che la conserva nel telefono.

## Costruire una versione

`bash tool/costruisci.sh` compila, lascia il risultato in `build/web` e lo copia in `compilata/`, che va nel repository insieme ai sorgenti. Se manca qualcosa si ferma e dice che cosa, senza toccare la versione di prima. Dopo il push, il Raspberry prende la versione nuova da solo entro qualche minuto.

Poi `node tool/prova.mjs` la apre in Edge e controlla che parta, che stia dentro gli spazi dell'iPhone, che non chieda niente fuori, che passi da sola a una versione nuova e che si riapra a server spento. **Va fatto sempre dopo un aggiornamento di Flutter**: la pagina corregge due abitudini della 3.47.9 (i commenti in `web/index.html` dicono quali), e un'altra versione potrebbe averne di diverse.

## Senza rete e aggiornamenti

- **La prima apertura** scarica tutto: circa 12 MB, 5,6 con la compressione di nginx. Appena l'app si vede, `sw.js` la mette in un deposito del telefono. L'app aggiunta alla Home dell'iPhone ha un deposito suo: la prima volta va aperta da lì con la rete.
- **Le altre volte** l'app arriva dal deposito. Al server vanno solo le chiamate a `/carta/api` e a `/casa/api`, che `sw.js` non tocca, e il controllo delle versioni: a ogni apertura, al ritorno dopo più di un minuto e ogni ora.
- **Una versione nuova** si scarica in sottofondo, solo i file cambiati, e ogni file si confronta con la sua impronta. Entra in servizio quando ci sono tutti. Se lo scaricamento si interrompe resta quella di prima, e la volta dopo si riprende da dov'era.
- **La si vede** alla prossima apertura. Se l'app è aperta, la pagina si ricarica da sola appena la versione nuova è pronta, ma solo se nessuno la sta usando: non è ancora stata toccata (da quando si è aperta, o da quando è tornata dopo più di un minuto), o è nascosta da più di un minuto. Mai con qualcosa di scritto e non salvato: lo dice `segnaOccupato` in `lib/comune/eventi.dart`.
- **Due versioni non si mescolano.** I file stanno in cartelle con l'impronta nel nome (`codice-…`, `motore-…`), quindi un indirizzo non cambia mai contenuto. Il deposito vecchio si toglie quando nessuna pagina lo usa più.

Il server deve servire la cartella così com'è, con `Cache-Control: no-cache`, `ETag` e i tipi giusti: senza `text/javascript` e `application/wasm` l'app non parte.

## Che cosa si può fare senza rete

**Si registra, non si amministra.** Le spese scritte e le foto degli scontrini si salvano sempre sul telefono (IndexedDB) e partono da sole appena si può: le spese da `lib/spese/archivio.dart`, le foto da `lib/scontrini/coda_foto.dart`, un pezzo alla volta e riprendendo da quello che manca. Rimandare la stessa cosa non crea doppioni: gli id li fa il telefono.

Mese, anni, progetti, garanzie e ricorrenti mostrano gli ultimi dati visti, e lo dicono. Gli scontrini che si possono ancora rendere, e quelli in garanzia aperti negli ultimi 60 giorni, si riaprono anche in un negozio dove non c'è campo, con la scheda per la cassa. Tutto il resto vuole il server: se non risponde l'app lo dice, e quello che è scritto resta sulla pagina.

## Reso e garanzia

Sono due cose diverse, e l'app non le mescola (`lib/scontrini/scadenze.dart`). Il **reso** di quello che funziona lo permette il negozio, per i giorni che vuole lui: il servizio li conosce per i negozi più comuni e li mette da solo sullo scontrino. La **garanzia** vale solo per i difetti: per legge due anni dalla consegna, e ne risponde il negozio. La Spesa mostra in grande la scadenza che conta adesso, e finito il reso passa da sola alla garanzia. In `lib/garanzie/` ci sono le cose tenute, con lo scontrino e il libretto.

Della foto di uno scontrino si tiene solo lui, dritto e preso dall'originale, così resta nitido (`lib/comune/ritaglio*.dart`). Dove sia lo dice un voto dato a decine di migliaia di riquadri possibili, con i pesi imparati da foto di scontrini veri: sul telefono, senza mandare niente a nessuno. Se non è sicuro lo dice; se non lo trova la foto resta intera; e in ogni caso «Sistema il taglio» lascia spostare gli angoli a mano. Quella intera non si conserva.

Per un reso certi negozi non si accontentano dello scontrino: vogliono anche i codici del pagamento con la carta (`AUT`, `STAN`), con cui il loro terminale lo ritrova. Si leggono dalla ricevuta della carta, se la si fotografa come ultimo pezzo, o si scrivono in «Tutti i dati fiscali». Stanno nella scheda per la cassa, con data, ora e totale.

Lo scontrino che il negozio dà quando si rende qualcosa si fotografa come gli altri (`lib/scontrini/reso_page.dart`): l'app trova da sola quello originale, e resta da confermare. Da lì in poi c'è solo l'originale, che dice quanto è costato davvero, che cosa ne resta e che cosa si è reso (`lib/scontrini/spesa_page.dart`). Se l'app non è sicura, la stessa pagina chiede quale è; se manca, di fotografarlo.

Con un prodotto in mano se ne fotografa il codice a barre, da «Cerca», e si arriva al suo scontrino: quanto è costato, fino a quando si può rendere, e la scheda per la cassa. Funziona con i negozi che quel codice lo stampano accanto a ogni articolo. Nella scheda c'è anche il codice a barre dello scontrino stesso, se era in fondo, ridisegnato per essere letto dallo schermo.

Lo stesso scontrino non entra due volte. A dire quale è sono la matricola del registratore e il numero, cioè la chiusura fiscale e il progressivo, comunque siano scritti. Se uno dei due manca o si legge male, ma il resto è uguale, l'app chiede «È lo stesso scontrino?»; e se si corregge qualcosa lo riguarda prima di confermare.

## L'accesso

L'accesso dura un anno, sul dispositivo e nel browser dove si è entrati: Safari, Chrome e l'app sulla schermata Home hanno memorie separate. Con «Salva la password» la password resta su quel dispositivo cifrata con AES-GCM, e la chiave la custodisce il browser senza darla a nessuno (`lib/accesso/cassaforte_web.dart`). Si usa per rientrare, ma non si può leggere.

## Gli avvisi

Si accendono dal Profilo. Su iPhone arrivano solo all'app aggiunta alla Home, da iOS 16.4 in poi. Li manda il servizio, cifrati per quel telefono; `web/sw.js` li mostra, e toccandoli apre la pagina giusta. `lib/avvisi/` ricontrolla l'iscrizione a ogni avvio, perché il browser la può cambiare quando vuole.

## Niente richieste fuori

Il motore di disegno e i caratteri vengono dal Raspberry. Per i caratteri che mancano, in pratica le emoji, Flutter andrebbe a prenderli da Google: qui è spento, e al loro posto si vede un rettangolo vuoto. Il testo si salva comunque giusto.

## Le icone

Cambiato `tool/icona.svg`, si rifanno con `bash tool/icone.sh`. Il segno è disegnato anche in `web/index.html`, per l'avvio. Su iPhone l'icona si legge quando si aggiunge l'app alla Home: per vedere quella nuova l'app va tolta e rimessa, e con lei se ne va dal telefono quello che non è ancora stato inviato.

## Licenze

Icone e caratteri hanno le loro: sono in [LICENZE.md](LICENZE.md).
