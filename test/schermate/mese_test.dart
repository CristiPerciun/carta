import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:carta/accesso/accesso_page.dart';
import 'package:carta/comune/giorno.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/mese/attesa.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/mese/riquadri.dart';
import 'package:carta/progetti/progetto.dart';
import 'package:carta/ricorrenti/ricorrenti_page.dart';
import 'package:carta/scontrini/scatta_page.dart';
import 'package:carta/scontrini/scontrino.dart';
import 'package:carta/spese/avvio.dart';
import 'package:carta/spese/coda.dart';
import 'package:carta/spese/correggi_page.dart';
import 'package:carta/spese/elenco_page.dart';
import 'package:carta/spese/nuova_page.dart';
import 'package:carta/spese/spesa.dart';

import 'attrezzi.dart';

const assente = ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde: manca la rete, oppure è fermo.');

VistaMese mese({
  int totale = 92285,
  int? confronto,
  bool vuoto = false,
  List<Fetta>? diviso,
  List<Attesa> aspetta = const [],
  bool vecchia = false,
  DateTime? aggiornata,
}) => VistaMese(
  mese: gennaio,
  spese: vuoto ? const [] : spese,
  totale: vuoto ? 0 : totale,
  confronto: confronto,
  stessoGiorno: true,
  fette: vuoto ? const [] : diviso ?? fette,
  attese: aspetta,
  aggiornata: aggiornata,
  vecchia: vecchia,
);

AsyncValue<Avvio> con(List<Progetto> progetti) => AsyncData(Avvio(categorie: categorie, progetti: progetti));

void main() {
  group('ci sta tutto:', () {
    inOgniMisura('il mese dei disegni', (tester, misura) async {
      await apri(tester);
      expect(find.text('Gennaio'), findsOneWidget);
      expect(find.text('SABATO 16 · 2027'), findsOneWidget);
      expect(find.text('311,45 in più di dicembre, allo stesso giorno'), findsOneWidget);
      expect(find.text('restano €\u00A03.107,40'), findsOneWidget);
      await foto(tester, 'mese/01 pieno $misura');
      await tester.drag(find.byType(MesePage), const Offset(0, -2000));
      await assesta(tester);
      expect(find.text('Mobile lavabo'), findsOneWidget);
      await foto(tester, 'mese/02 pieno in fondo $misura');
    });

    inOgniMisura('la coda, i dati vecchi e un progetto oltre il budget', (tester, misura) async {
      await apri(
        tester,
        mese: AsyncData(mese(confronto: -20450, vecchia: true, aggiornata: DateTime(2027, 1, 15, 21, 40))),
        dati: con([
          Progetto(id: 'b', nome: 'Bagno', budget: 450000, speso: 1462000, spese: 31, ultima: DateTime(2027, 1, 13)),
        ]),
        coda: FintaCoda([Operazione(n: 1, dopo: conad), Operazione(n: 2, dopo: bar)]),
      );
      expect(find.text('204,50 in meno di dicembre, allo stesso giorno'), findsOneWidget);
      expect(find.text('Il Raspberry non risponde: dati di ieri alle 21:40'), findsOneWidget);
      expect(find.text('325%'), findsOneWidget);
      await foto(tester, 'mese/03 coda e dati vecchi $misura');
    });

    inOgniMisura('una spesa rifiutata e un progetto senza budget', (tester, misura) async {
      await apri(
        tester,
        mese: AsyncData(mese(aspetta: attese)),
        dati: con([const Progetto(id: 'b', nome: 'Bagno', speso: 1239260, spese: 6)]),
        coda: FintaCoda([
          Operazione(n: 1, dopo: conad, errore: "Il progetto non c'è più: sceglilo di nuovo"),
          Operazione(n: 2, dopo: bar),
        ]),
      );
      expect(find.text('9 spese'), findsOneWidget);
      expect(find.text('senza budget'), findsOneWidget);
      await foto(tester, 'mese/04 rifiutata, senza budget $misura');
    });

    inOgniMisura('il primo giorno, senza niente', (tester, misura) async {
      await apri(tester, mese: AsyncData(mese(vuoto: true)), dati: con(const []));
      expect(find.text('Nessuna spesa a gennaio'), findsOneWidget);
      expect(find.text('Nessuno in corso'), findsOneWidget);
      expect(find.text('Ti aspettano'), findsNothing);
      await foto(tester, 'mese/05 primo giorno $misura');
    });

    inOgniMisura('mentre arriva', (tester, misura) async {
      await apri(tester, mese: const AsyncLoading(), dati: const AsyncLoading());
      expect(find.text('Scrivi'), findsOneWidget);
      await foto(tester, 'mese/06 in arrivo $misura');
    });

    inOgniMisura('se non arriva', (tester, misura) async {
      await apri(
        tester,
        mese: const AsyncError(assente, StackTrace.empty),
        dati: const AsyncError(assente, StackTrace.empty),
        coda: FintaCoda([Operazione(n: 1, dopo: conad)]),
      );
      expect(find.text(assente.messaggio), findsOneWidget);
      await foto(tester, 'mese/07 guasto $misura');
    });

    inOgniMisura('nomi lunghi e importi grandi', (tester, misura) async {
      await apri(
        tester,
        mese: AsyncData(
          VistaMese(
            mese: gennaio,
            spese: [
              spesa('a', 'Falegnameria artigiana Bonfiglioli e figli, tavolo in rovere su misura', 98765432),
              spesa('b', 'Supercalifragilistichespiralidoso', -2200, rimborsoDi: 'a', progetto: 'lungo'),
            ],
            totale: 98763232,
            confronto: 88763232,
            stessoGiorno: true,
            fette: const [
              Fetta(nome: 'Una categoria con un nome lungo quaranta', importo: 98765432, colore: 6),
              Fetta(nome: 'Salute', importo: 1, colore: 7),
              Fetta(nome: 'Persona', importo: 1, colore: 8),
              Fetta(nome: 'Altro', importo: 1),
            ],
            attese: [
              Attesa(
                tipo: TipoAttesa.scadenza,
                id: 'x',
                titolo: 'Assicurazione della casa e del garage con la franchigia',
                data: DateTime(2027, 1, 8),
              ),
            ],
          ),
        ),
        dati: con([
          Progetto(
            id: 'lungo',
            nome: 'Rifacimento completo del bagno al primo piano e lavanderia',
            budget: 99999999,
            speso: 98765432,
            spese: 214,
            ultima: DateTime(2027, 1, 15),
          ),
        ]),
        coda: FintaCoda([for (var i = 0; i < 128; i++) Operazione(n: i, dopo: spesa('s$i', 'Prova $i', 100))]),
      );
      await foto(tester, 'mese/08 nomi lunghi $misura');
      await tester.drag(find.byType(MesePage), const Offset(0, -2000));
      await assesta(tester);
      await foto(tester, 'mese/09 nomi lunghi in fondo $misura');
    });
  });

  group('i tocchi:', () {
    testWidgets('Scatta porta alla pagina della foto', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester);
      await tocca(tester, find.text('Scatta'));
      expect(find.byType(ScattaPage), findsOneWidget);
      expect(indirizzoDi(tester), '/scatta');
    });

    testWidgets('la frase in basso se ne va da sola', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester);
      await tocca(tester, find.text('Scrivi'));
      await tester.enterText(find.byType(TextField), 'bar 3,20');
      await assesta(tester);
      await tocca(tester, find.text('Salva la spesa'));
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await assesta(tester);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('cominciato senza rete, dice che ci sono solo le spese scritte qui', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, mese: AsyncData(mese(vecchia: true)));
      expect(find.text('Il Raspberry non risponde: per ora vedi solo le spese scritte qui'), findsOneWidget);
    });

    testWidgets('ogni cosa porta al suo posto', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester);
      await tocca(tester, find.text('Scrivi'));
      expect(find.byType(NuovaPage), findsOneWidget);
      expect(indirizzoDi(tester), '/nuova');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.byType(NuovaPage), findsNothing);

      await tocca(tester, find.text('Tutte'));
      expect(find.byType(ElencoPage), findsOneWidget);
      expect(indirizzoDi(tester), '/spese/2027-01');
      await tocca(tester, find.bySemanticsLabel('Mese'));
      expect(find.byType(ElencoPage), findsNothing);

      await tocca(tester, find.text('Conad'));
      expect(find.byType(CorreggiPage), findsOneWidget);
      expect(indirizzoDi(tester), '/spesa/2027-01/conad');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));

      await tocca(tester, find.text('Bagno'));
      expect(indirizzoDi(tester), '/progetti/bagno', reason: 'il progetto che si vede nel riquadro');
    });

    testWidgets("senza un progetto in corso il riquadro porta all'elenco", (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, dati: con([garage, terrazzo]));
      await tocca(tester, find.text('Nessuno in corso'));
      expect(indirizzoDi(tester), '/progetti');
    });

    testWidgets('ogni riga che aspetta porta dove la si sistema', (tester) async {
      schermo(tester, const Size(390, 844));
      for (final (riga, indirizzo) in const [('Tecnomat', '/scontrino/s'), ('Piastrelle', '/scontrino/p/spesa')]) {
        await apri(tester);
        await tocca(tester, find.text(riga));
        expect(indirizzoDi(tester), indirizzo);
        await tester.pumpWidget(const SizedBox());
      }
      await apri(tester);
      await tester.ensureVisible(find.text('Luce'));
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.text('Luce')));
      await tester.tap(find.text('Luce'));
      // Si guarda subito: la pagina delle ricorrenti porta in vista quell'importo e toglie la domanda dall'indirizzo
      expect(router.routeInformationProvider.value.uri.toString(), '/ricorrenti?scrivi=l');
      await assesta(tester);
      expect(find.byType(RicorrentiPage), findsOneWidget);
    });

    testWidgets('una spesa nata da uno scontrino apre lo scontrino, e il suo rimborso pure', (tester) async {
      schermo(tester, const Size(390, 844));
      final nata = Spesa.daJson({...spesa('n', 'Tecnomat', 8430).toJson(), 'scontrino': 's'});
      final resa = Spesa.daJson({...spesa('r', 'Reso Tecnomat', -2200, rimborsoDi: 'n').toJson(), 'scontrino': 's'});
      for (final riga in ['Tecnomat', 'Reso Tecnomat']) {
        await apri(
          tester,
          mese: AsyncData(VistaMese(mese: gennaio, spese: [resa, nata], totale: 6230)),
        );
        expect(find.text('Ieri · alimentari · rimborso'), findsOneWidget);
        await tocca(tester, find.text(riga));
        expect(indirizzoDi(tester), '/scontrino/s/spesa');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('R10: finché uno scontrino si legge si riguarda il mese, qualche volta subito e poi di rado', (
      tester,
    ) async {
      schermo(tester, const Size(390, 844));
      final letti = <AnnoMese>[];
      Attesa inLettura(StatoScontrino stato) =>
          Attesa(tipo: TipoAttesa.scontrino, id: 's', titolo: 'Scontrino', stato: stato);
      await apri(
        tester,
        mese: AsyncData(mese(aspetta: [inLettura(StatoScontrino.daLeggere)])),
        aggiorna: (m) async => letti.add(m),
      );
      expect(find.text('Foto arrivata, la sto leggendo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 3));
      expect(letti, [gennaio, gennaio]);
      await tester.pump(const Duration(minutes: 10));
      expect(letti.length, lessThan(12));

      // con un'altra pagina davanti non lo guarda nessuno
      final finora = letti.length;
      await tocca(tester, find.text('Scrivi'));
      await tester.pump(const Duration(minutes: 30));
      expect(letti.length, finora);

      await tester.pumpWidget(const SizedBox());
      letti.clear();
      await apri(
        tester,
        mese: AsyncData(mese(aspetta: [inLettura(StatoScontrino.letto)])),
        aggiorna: (m) async => letti.add(m),
      );
      await tester.pump(const Duration(minutes: 10));
      expect(letti, isEmpty, reason: 'non c\'è niente da seguire');
    });

    testWidgets('tirando giù si rilegge il mese', (tester) async {
      schermo(tester, const Size(390, 844));
      final letti = <AnnoMese>[];
      await apri(tester, aggiorna: (m) async => letti.add(m));
      await tester.fling(find.text('Speso finora'), const Offset(0, 400), 1000);
      await assesta(tester);
      expect(letti, [gennaio]);
    });

    testWidgets('se il mese non arriva si riprova', (tester) async {
      schermo(tester, const Size(390, 844));
      final letti = <AnnoMese>[];
      await apri(tester, mese: const AsyncError(assente, StackTrace.empty), aggiorna: (m) async => letti.add(m));
      await tocca(tester, find.text('Riprova'));
      expect(letti, [gennaio]);
      // scrivere si può lo stesso
      await tocca(tester, find.text('Scrivi'));
      expect(find.byType(NuovaPage), findsOneWidget);
    });

    testWidgets('un account senza profilo può solo cambiare account', (tester) async {
      schermo(tester, const Size(390, 844));
      const errore = ErroreRete(TipoErrore.nonAmmesso, 'Questo account non ha un profilo in Carta.');
      await apri(tester, mese: const AsyncError(errore, StackTrace.empty));
      expect(find.text(errore.messaggio), findsOneWidget);
      await foto(tester, 'mese/11 senza profilo 390x844');
      await tocca(tester, find.text('Entra con un altro account'));
      expect(find.byType(AccessoPage), findsOneWidget);
    });
  });

  group('la coda:', () {
    final rifiutata = Operazione(n: 1, dopo: conad, errore: "Il progetto non c'è più: sceglilo di nuovo.");

    inOgniMisura('il foglio', (tester, misura) async {
      await apri(
        tester,
        coda: FintaCoda([
          rifiutata,
          Operazione(n: 2, dopo: bar),
          Operazione(n: 3, prima: bar, dopo: spesa('benzina', 'Benzina', 5500)),
          Operazione(n: 4, prima: spesa('internet', 'Internet', 2790)),
        ]),
      );
      await tocca(tester, find.bySemanticsLabel(RegExp('da sistemare')));
      expect(find.text(rifiutata.errore!), findsOneWidget);
      expect(find.text('Ieri · nuova'), findsWidgets);
      await foto(tester, 'mese/12 foglio della coda $misura');
    });

    testWidgets('si prova adesso, e quando è partito tutto il foglio si chiude', (tester) async {
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda([Operazione(n: 1, dopo: conad), Operazione(n: 2, dopo: bar)]);
      await apri(tester, coda: coda);
      expect(find.text('2 da inviare'), findsOneWidget);
      await tocca(tester, find.text('2 da inviare'));
      await foto(tester, 'mese/13 foglio in attesa 390x844');
      await tocca(tester, find.text('Prova adesso'));
      expect(coda.chiamate, ['invia']);
      expect(find.text('Ancora niente: il Raspberry non risponde.'), findsOneWidget);
      await foto(tester, 'mese/13b provato, ancora niente 390x844');
      coda.parteTutto();
      await assesta(tester);
      expect(find.text('Prova adesso'), findsNothing);
      expect(find.text('2 da inviare'), findsNothing);
    });

    testWidgets('una rifiutata si corregge', (tester) async {
      schermo(tester, const Size(390, 844));
      await apri(tester, coda: FintaCoda([rifiutata]));
      await tocca(tester, find.text('1 da sistemare'));
      await tocca(tester, find.text('Correggi'));
      expect(indirizzoDi(tester), '/spesa/2027-01/conad');
      expect(find.textContaining("Il progetto non c'è più"), findsOneWidget);
    });

    testWidgets('una rifiutata si riprova', (tester) async {
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda([rifiutata]);
      await apri(tester, coda: coda);
      await tocca(tester, find.text('1 da sistemare'));
      await tocca(tester, find.text('Riprova'));
      expect(coda.chiamate, ['salva conad']);
    });

    testWidgets('se il telefono non ci riesce lo dice', (tester) async {
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda([rifiutata])..guasto = const ErroreRete(TipoErrore.guasto, 'Non riesco a salvarla.');
      await apri(tester, coda: coda);
      await tocca(tester, find.text('1 da sistemare'));
      await tocca(tester, find.text('Riprova'));
      expect(find.text('Non riesco a salvarla.'), findsOneWidget);
      await tocca(tester, find.text('Scarta'));
      await tocca(tester, find.text('Butta via'));
      expect(find.text('Non riesco a salvarla.'), findsOneWidget);
      expect(find.text(rifiutata.errore!), findsOneWidget);
    });

    testWidgets('scartarla chiede prima', (tester) async {
      schermo(tester, const Size(390, 844));
      final coda = FintaCoda([rifiutata]);
      await apri(tester, coda: coda);
      await tocca(tester, find.text('1 da sistemare'));
      await tocca(tester, find.text('Scarta'));
      expect(find.text('Butti via questa spesa?'), findsOneWidget);
      await foto(tester, 'mese/14 scartare 390x844');
      await tocca(tester, find.text('Tienila qui'));
      expect(coda.chiamate, isEmpty);
      await tocca(tester, find.text('Scarta'));
      await tocca(tester, find.text('Butta via'));
      expect(coda.chiamate, ['scarta conad']);
      expect(find.text('1 da sistemare'), findsNothing);
    });
  });

  group('le frasi:', () {
    VistaMese v({int? confronto, bool stessoGiorno = true, int quante = 1}) =>
        VistaMese(mese: gennaio, spese: spese.take(quante).toList(), confronto: confronto, stessoGiorno: stessoGiorno);

    test('il confronto con il mese prima', () {
      expect(fraseConfronto(v(confronto: 31145)), '311,45 in più di dicembre, allo stesso giorno');
      expect(fraseConfronto(v(confronto: -5, stessoGiorno: false)), '0,05 in meno di dicembre');
      expect(fraseConfronto(v(confronto: 0)), 'Uguale a dicembre, allo stesso giorno');
      expect(fraseConfronto(v()), '1 spesa');
      expect(fraseConfronto(v(quante: 7)), '7 spese');
      expect(fraseConfronto(v(quante: 0)), 'Nessuna spesa a gennaio');
    });

    test('che cosa aspetta', () {
      Attesa a(TipoAttesa tipo, [DateTime? data, int? importo]) =>
          Attesa(tipo: tipo, id: 'x', titolo: 'X', data: data, importo: importo);
      String frase(TipoAttesa tipo, [DateTime? data, int? importo]) => fraseAttesa(a(tipo, data, importo), oggi);

      expect(frase(TipoAttesa.scontrino, oggi, 8430), 'Scontrino letto, da confermare');
      expect(frase(TipoAttesa.scontrino, oggi), 'Scontrino da compilare');
      String aChePunto(StatoScontrino stato) =>
          fraseAttesa(Attesa(tipo: TipoAttesa.scontrino, id: 'x', titolo: 'X', stato: stato), oggi);
      expect(aChePunto(StatoScontrino.daLeggere), 'Foto arrivata, la sto leggendo');
      expect(aChePunto(StatoScontrino.illeggibile), 'Non si legge: rifalla, o compilalo a mano');
      expect(frase(TipoAttesa.scadenza, DateTime(2027, 1, 20)), "Scade il 20, scrivi l'importo");
      expect(frase(TipoAttesa.scadenza, oggi), "Scade oggi, scrivi l'importo");
      expect(frase(TipoAttesa.scadenza, DateTime(2027, 1, 17)), "Scade domani, scrivi l'importo");
      expect(frase(TipoAttesa.scadenza, DateTime(2027, 1, 11)), "Scaduta l'11, scrivi l'importo");
      expect(frase(TipoAttesa.scadenza, DateTime(2027, 2, 3), 2790), 'Scade il 3 febbraio, da confermare');
      expect(frase(TipoAttesa.reso, DateTime(2027, 1, 22)), 'Reso possibile fino al 22 gennaio');
      expect(frase(TipoAttesa.reso, oggi), 'Reso possibile fino a oggi');

      expect(mancano(a(TipoAttesa.scontrino, oggi, 8430), oggi), '84,30');
      expect(mancano(a(TipoAttesa.scadenza, oggi), oggi), isNull);
      expect(mancano(a(TipoAttesa.reso, DateTime(2027, 1, 22)), oggi), '6 giorni');
      expect(mancano(a(TipoAttesa.reso, DateTime(2027, 1, 17)), oggi), '1 giorno');
      expect(mancano(a(TipoAttesa.reso, oggi), oggi), 'oggi');
    });

    test('il progetto in corso è quello con la spesa più recente', () {
      Progetto p(String id, {DateTime? ultima, int modificato = 0, StatoProgetto stato = StatoProgetto.inCorso}) =>
          Progetto(id: id, nome: id, ultima: ultima, modificato: modificato, stato: stato);
      expect(progettoInCorso(const []), isNull);
      expect(progettoInCorso([p('a', stato: StatoProgetto.finito, ultima: oggi)]), isNull);
      expect(
        progettoInCorso([
          p('a', ultima: DateTime(2027, 1, 3)),
          p('b'),
          p('c', ultima: oggi),
          p('d', stato: StatoProgetto.daFare),
        ])!.id,
        'c',
      );
      expect(progettoInCorso([p('a', modificato: 1), p('b', modificato: 9)])!.id, 'b');
    });

    test('quanto resta', () {
      Progetto p(int? budget, int speso) => Progetto(id: 'p', nome: 'P', budget: budget, speso: speso);
      expect(fraseResta(p(450000, 139260)), 'restano €\u00A03.107,40');
      expect(fraseResta(p(1000, 1000)), 'budget finito');
      expect(fraseResta(p(1000, 13000)), '€\u00A0120,00 oltre il budget');
      expect(fraseResta(p(null, 5)), 'senza budget');
    });
  });
}
