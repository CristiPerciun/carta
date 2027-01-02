import 'dart:async';

import 'package:carta/comune/giorno.dart';
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/scontrini/controlla_page.dart';
import 'package:carta/scontrini/dati_page.dart';
import 'package:carta/scontrini/foto_page.dart';
import 'package:carta/scontrini/scatta_page.dart';
import 'package:carta/scontrini/spesa_page.dart';
import 'package:carta/spese/coda.dart';
import 'package:carta/spese/spesa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attrezzi_scontrini.dart';

const qui = '/scontrino/tecnomat', telefono = Size(390, 844);

/// Nessuno l'ha letto: dal codice 2D si sa quanto e quando, il resto è da scrivere.
Json daCompilare([Json campi = const {}]) => tecnomat('tecnomat', {
  'lettura': 'mano',
  for (final k in const [
    'nome',
    'indirizzo',
    'partita_iva',
    'pagamento',
    'categoria',
    'ambito',
    'progetto',
    'giorni_reso',
  ])
    k: null,
  'reso_entro': null,
  'iva': <Json>[],
  'articoli': <Json>[],
  'controlli': [
    {'chiave': 'somma', 'esito': 'manca', 'frase': 'Nessun articolo letto', 'altro': null},
    {'chiave': 'codice', 'esito': 'bene', 'frase': 'Totale, data e numero uguali al codice 2D', 'altro': null},
    {'chiave': 'doppione', 'esito': 'bene', 'frase': 'Mai registrato prima', 'altro': null},
  ],
  'modificato': DateTime(2027, 1, 16, 12).millisecondsSinceEpoch,
  ...campi,
});

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);
bool acceso(WidgetTester tester, String scritta) => tester.widget<Pulsante>(pulsante(scritta)).onTap != null;

/// Apre lo scontrino [s], che è già sul server.
Future<Fuori> apre(WidgetTester tester, Json s, {Size grandezza = telefono, String indirizzo = qui}) async {
  schermo(tester, grandezza);
  final f = Fuori()..metti(s);
  await f.apre(tester, indirizzo);
  await assesta(tester);
  return f;
}

/// L'app va in sottofondo, o torna.
Future<void> nascondi(WidgetTester tester, bool nascosta) async {
  for (final s
      in nascosta
          ? const [AppLifecycleState.inactive, AppLifecycleState.hidden]
          : const [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await tester.pump();
}

void main() {
  setUpAll(preparaFoto);

  group('ci sta tutto:', () {
    inOgniMisura('R11: letto, con un dubbio e la somma che non torna', (tester, misura) async {
      final f = Fuori()..metti(tecnomat());
      await f.apre(tester, qui);
      await conLeFoto(tester);
      expect(find.text('Mancano €\u00A06,45 negli articoli'), findsOneWidget);
      expect(find.text('Quantità poco leggibile, è giusta?'), findsOneWidget);
      expect(find.text('Sei articoli'), findsOneWidget);
      await foto(tester, 'controlla/01 dubbio $misura');
      await tester.drag(find.byType(ControllaPage), const Offset(0, -3000));
      await assesta(tester);
      expect(find.text('Reso fino al 15 febbraio'), findsOneWidget);
      expect(pulsante('Conferma lo stesso'), findsOneWidget);
      await foto(tester, 'controlla/02 dubbio in fondo $misura');

      await tocca(tester, find.bySemanticsLabel(RegExp('Un pezzo in più')));
      await tocca(tester, find.text('In detrazione'));
      expect(find.text('Tieni la carta fino al 31 dicembre 2042'), findsOneWidget);
      expect(pulsante('Conferma €\u00A084,30'), findsOneWidget);
      await foto(tester, 'controlla/03 torna $misura');
    });

    inOgniMisura('R14: diviso tra due progetti', (tester, misura) async {
      final f = Fuori()..metti(tecnomat());
      await f.apre(tester, qui);
      await tocca(tester, find.text('Dividi tra due'));
      await foto(tester, 'controlla/04 con chi $misura');
      await tocca(tester, find.text('Garage').last);
      expect(find.text('Scegli che cosa va in Garage'), findsOneWidget);
      await tocca(tester, find.text('Garage').first);
      await foto(tester, 'controlla/05 diviso $misura');
      await tester.drag(find.byType(ControllaPage), const Offset(0, -3000));
      await assesta(tester);
      expect(find.text('Due progetti'), findsOneWidget);
      await foto(tester, 'controlla/06 diviso in fondo $misura');
    });

    inOgniMisura('R7: compilato a mano, con la foto davanti', (tester, misura) async {
      final f = Fuori()..metti(daCompilare());
      await f.apre(tester, qui);
      await conLeFoto(tester);
      expect(find.byType(VistaFoto), findsOneWidget);
      await foto(tester, 'controlla/07 a mano $misura');
      // con la tastiera la foto resta, e la riga in cui si scrive si vede
      await tester.tap(find.text('come si chiama'));
      tester.view.viewInsets = FakeViewPadding(bottom: tester.view.physicalSize.height * .42);
      await assesta(tester);
      expect(tester.getRect(find.byType(VistaFoto)).height, greaterThan(80));
      final campo = tester.getRect(find.byType(TextField).first);
      expect(campo.bottom, lessThan(tester.view.physicalSize.height * .58 / 2));
      await foto(tester, 'controlla/08 a mano con la tastiera $misura');
    });

    inOgniMisura('R8 e R9: in lettura, in ritardo, illeggibile', (tester, misura) async {
      final f = Fuori()..metti(tecnomat('tecnomat', {'stato': 'da_leggere', 'lettura': 'attesa', 'nome': null}));
      await f.apre(tester, qui);
      await conLeFoto(tester);
      expect(find.text('Lo sto leggendo'), findsOneWidget);
      await foto(tester, 'controlla/09 in lettura $misura');

      f.server.scontrini['tecnomat']!['errore'] = 'La quota gratuita di oggi è finita: si rinnova domattina';
      await tester.pump(const Duration(seconds: 3));
      await conLeFoto(tester);
      expect(find.textContaining('La quota gratuita di oggi è finita'), findsOneWidget);
      await foto(tester, 'controlla/10 in ritardo $misura');

      f.server.scontrini['tecnomat']!.addAll({'stato': 'illeggibile', 'errore': 'Non mi sembra uno scontrino'});
      await tester.pump(const Duration(seconds: 6));
      await conLeFoto(tester);
      expect(find.text('Non si legge'), findsOneWidget);
      await foto(tester, 'controlla/11 illeggibile $misura');
    });

    inOgniMisura('R13: già registrato', (tester, misura) async {
      final f = Fuori()..metti(doppio());
      await f.apre(tester, qui);
      expect(find.text('È già registrato, il 3 gennaio'), findsOneWidget);
      await foto(tester, 'controlla/12 doppione $misura');
    });

    inOgniMisura('i fogli: un articolo, i giorni, la categoria', (tester, misura) async {
      final f = Fuori()..metti(tecnomat());
      await f.apre(tester, qui);
      await tocca(tester, find.text('Colla piastrelle C2, 25 kg'));
      await foto(tester, 'controlla/13 foglio articolo $misura');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      await tocca(tester, find.text('Aggiungi un articolo'));
      await foto(tester, 'controlla/14 foglio articolo nuovo $misura');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      await tocca(tester, find.text('30 giorni'));
      await foto(tester, 'controlla/15 foglio giorni $misura');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      await tocca(tester, find.text('Casa e lavori, di casa'));
      await foto(tester, 'controlla/16 foglio categoria $misura');
    });

    inOgniMisura('tutti i dati fiscali', (tester, misura) async {
      final f = Fuori()..metti(tecnomat());
      await f.apre(tester, '$qui/dati');
      await foto(tester, 'controlla/17 dati fiscali $misura');
      await tester.drag(find.byType(DatiPage), const Offset(0, -3000));
      await assesta(tester);
      await foto(tester, 'controlla/18 dati fiscali in fondo $misura');
    });

    inOgniMisura('nomi lunghi, tanti articoli, importi grandi', (tester, misura) async {
      final f = Fuori()
        ..metti(
          tecnomat('tecnomat', {
            'nome': 'Ferramenta e materiali edili Bonfiglioli di Bonfiglioli Giuseppe e figli',
            'totale': 98765432,
            'numero': '00000000412-00000000087',
            'articoli': [
              articolo(
                1,
                'Supercalifragilistichespiralidoso in confezione da centoventi pezzi misti',
                98765432,
                quantita: 123456000,
                dubbio: 'Si leggono male sia il nome sia il prezzo di questa riga, controllali tutti e due',
              ),
              for (var i = 2; i < 40; i++) articolo(i, 'Articolo numero $i', i == 5 ? -500 : 100 * i),
            ],
          }),
        );
      await f.apre(tester, qui);
      expect(find.text('39 articoli'), findsOneWidget);
      await foto(tester, 'controlla/19 lungo $misura');
    });

    inOgniMisura('non arriva, e non c\'è più', (tester, misura) async {
      final f = Fuori()..server.guasto = (0, '');
      await f.apre(tester, qui);
      expect(find.text('Lo scontrino non arriva'), findsOneWidget);
      await foto(tester, 'controlla/20 non arriva $misura');
      f
        ..server.guasto = null
        ..metti(tecnomat('tecnomat', {'stato': 'scartato'}));
      await tocca(tester, find.text('Riprova'));
      expect(find.text("Questo scontrino non c'è più"), findsOneWidget);
    });
  });

  group('R10 e R11: i controlli e le correzioni', () {
    testWidgets('la somma si rifà a ogni tocco, e quando torna il dubbio si spegne', (tester) async {
      await apre(tester, tecnomat());
      expect(pulsante('Conferma lo stesso'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel(RegExp('Un pezzo in più')));
      expect(find.text('La somma degli articoli torna'), findsOneWidget);
      expect(find.text('2 × 6,45'), findsOneWidget);
      expect(find.text('Quantità poco leggibile, è giusta?'), findsNothing);
      expect(pulsante('Conferma €\u00A084,30'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel(RegExp('Un pezzo in più')));
      expect(find.text('Gli articoli superano il totale di €\u00A06,45'), findsOneWidget);
    });

    testWidgets('i controlli andati bene si leggono, partita IVA e data solo se non vanno', (tester) async {
      final s = tecnomat();
      await apre(tester, s);
      expect(find.text('Totale, data e numero uguali al codice 2D'), findsOneWidget);
      expect(find.text('Mai registrato prima'), findsOneWidget);
      expect(find.text('La partita IVA è valida'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      (s['controlli'] as List<dynamic>)[3] = {
        'chiave': 'partita_iva',
        'esito': 'male',
        'frase': 'La partita IVA non è valida',
        'altro': null,
      };
      await apre(tester, s);
      expect(find.text('La partita IVA non è valida'), findsOneWidget);
    });

    testWidgets('un articolo si corregge: quantità, prezzo e importo si rincorrono', (tester) async {
      final s = tecnomat();
      ((s['articoli'] as List<dynamic>).first as Json)['codice'] = '8020000000017';
      final f = await apre(tester, s);
      await tocca(tester, find.text('Colla piastrelle C2, 25 kg'));
      Finder campo(String nome) => find.descendant(
        of: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == nome),
        matching: find.byType(TextField),
      );
      String testo(String nome) => tester.widget<TextField>(campo(nome)).controller!.text;
      expect((testo('Quanti'), testo('Prezzo di uno'), testo('Importo')), ('2', '14,90', '29,80'));
      await tester.enterText(campo('Quanti'), '3');
      expect(testo('Importo'), '44,70');
      await tester.enterText(campo('Prezzo di uno'), '10');
      expect(testo('Importo'), '30,00');
      await tester.enterText(campo('Importo'), '36,00');
      expect(testo('Prezzo di uno'), '12,00');
      await tester.enterText(campo('Che cosa'), 'Colla rapida');
      await tocca(tester, find.text('Fatto'));
      expect(find.text('Colla rapida'), findsOneWidget);
      expect(find.text('3 × 12,00'), findsOneWidget);

      await tocca(tester, pulsante('Conferma lo stesso'));
      final riga = (f.server.corpi.last['articoli'] as List<dynamic>).first as Json;
      expect(riga, {
        'riga': 1,
        'descrizione': 'Colla rapida',
        'quantita': 3000,
        'prezzo': 1200,
        'sconto': 0,
        'importo': 3600,
        'iva': '22',
        'codice': '8020000000017',
        'parte': 0,
      }, reason: 'il codice a barre si tiene, anche se il nome lo si riscrive');
    });

    testWidgets('un articolo si toglie, e uno se ne aggiunge, anche uno sconto', (tester) async {
      final f = await apre(tester, tecnomat());
      await tocca(tester, find.text('Silicone sanitario'));
      await tocca(tester, find.text("Togli l'articolo"));
      expect(find.text('Cinque articoli'), findsOneWidget);
      await tocca(tester, find.text('Aggiungi un articolo'));
      await tocca(tester, find.text('Fatto'));
      expect(find.text("Scrivi che cos'è"), findsOneWidget);
      final campi = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
      await tester.enterText(campi.at(0), 'Buono sconto');
      await tester.enterText(campi.at(3), '5');
      await tocca(tester, find.text('È uno sconto: si toglie dal totale'));
      await tocca(tester, find.text('Fatto'));
      expect(find.text('−5,00'), findsOneWidget);
      await tocca(tester, pulsante('Conferma lo stesso'));
      final righe = [for (final a in f.server.corpi.last['articoli'] as List<dynamic>) (a as Json)['riga']];
      expect(righe, [1, 2, 3, 4, 5, 7], reason: 'il numero di una riga tolta non si riusa');
      expect(((f.server.corpi.last['articoli'] as List<dynamic>).last as Json)['importo'], -500);
    });

    testWidgets('categoria, di casa o personale, giorni per il reso e detrazione partono con la conferma', (
      tester,
    ) async {
      final f = await apre(tester, tecnomat());
      await tocca(tester, find.text('Casa e lavori, di casa'));
      await tocca(tester, find.text('Personale'));
      await tocca(tester, find.text('Persona'));
      expect(find.text('Persona, personale'), findsOneWidget);
      await tocca(tester, find.text('30 giorni'));
      await tocca(tester, find.text('14 giorni'));
      expect(find.text('Reso fino al 30 gennaio'), findsOneWidget);
      await tocca(tester, find.text('In detrazione'));
      expect(find.text('Tieni la carta fino al 31 dicembre 2042'), findsOneWidget);
      await tocca(tester, pulsante('Conferma lo stesso'));
      final corpo = f.server.corpi.last;
      expect((corpo['categoria'], corpo['ambito']), ('persona', 'personale'));
      expect((corpo['giorni_reso'], corpo['detrazione']), (14, true));
    });

    testWidgets('scegliere un progetto la fa di casa, finché non si dice il contrario', (tester) async {
      final f = await apre(tester, tecnomat('tecnomat', {'progetto': null, 'ambito': 'personale'}));
      expect(find.text('Casa e lavori, personale'), findsOneWidget);
      await tocca(tester, find.widgetWithText(Pillola, 'Bagno'));
      expect(find.text('Casa e lavori, di casa'), findsOneWidget);
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(f.server.corpi.last['ambito'], 'casa');
    });

    testWidgets('gli altri giorni si scrivono, e si può dire che non si rende', (tester) async {
      final f = await apre(tester, tecnomat());
      await tocca(tester, find.text('30 giorni'));
      await tester.enterText(find.byType(TextField), '100');
      await assesta(tester);
      await tocca(tester, find.text('Fatto'));
      expect(find.text('100 giorni'), findsOneWidget);
      await tocca(tester, find.text('100 giorni'));
      await tocca(tester, find.text('Non si rende'));
      expect(find.text('Non si può rendere'), findsOneWidget);
      // 0 e non null: è una scelta, e la prossima volta si propone questa
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(f.server.corpi.last['giorni_reso'], 0);
    });

    testWidgets('E8: se il negozio si conosce, i giorni sono già i suoi', (tester) async {
      const regole = {
        'negozio': 'IKEA',
        'giorni': 365,
        'frase': 'IKEA dà 365 giorni, con lo scontrino.',
        'fonte': 'https://www.esempio.it',
        'letto': '2026-12-28',
      };
      await apre(tester, tecnomat('tecnomat', {'nome': 'IKEA', 'giorni_reso': 365, 'termine': regole}));
      expect(find.text('Reso fino al 16 gennaio 2028'), findsOneWidget);
      expect(find.text('Sono i giorni che dà IKEA'), findsOneWidget);
      await foto(tester, 'controlla/18 i giorni del negozio');
      await tocca(tester, find.text('365 giorni'));
      expect(
        find.text('IKEA dà 365 giorni, con lo scontrino. Se sul tuo scontrino è scritto altro, vale quello.'),
        findsOneWidget,
      );
      await tocca(tester, find.text('60 giorni'));
      expect(find.text('Reso fino al 17 marzo'), findsOneWidget);
      expect(find.text('Sono i giorni che dà IKEA'), findsNothing, reason: 'li ha scelti chi lo controlla');
      await tocca(tester, find.text('60 giorni'));
      expect(find.text('365 giorni'), findsOneWidget, reason: 'quelli del negozio si possono sempre riprendere');
    });

    testWidgets('E8: se non li sa nessuno li mette il servizio, che guarda il nome confermato', (tester) async {
      final f = await apre(tester, tecnomat('tecnomat', {'giorni_reso': null, 'reso_entro': null}));
      expect(find.text('Se conosco il negozio, i giorni li metto io'), findsOneWidget);
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(f.server.corpi.last, containsPair('giorni_reso', null));
    });
  });

  group('tutti i dati fiscali:', () {
    testWidgets('ognuno si corregge, valgono in «Controlla», e partono con la conferma', (tester) async {
      final f = await apre(tester, tecnomat());
      await tocca(tester, find.text('Tutti i dati fiscali'));
      expect(indirizzoDi(tester), '$qui/dati');
      await scriviIn(tester, 'Negozio', 'Tecnomat Bologna');
      await scriviIn(tester, 'Indirizzo', 'Via Nuova 1');
      await scriviIn(tester, 'Partita IVA', '00000000001');
      await scriviIn(tester, 'Documento n.', '0412-0088');
      await scriviIn(tester, 'Matricola', '99abc000001');
      await scriviIn(tester, 'Ora', '9.05');
      await scriviIn(tester, 'Totale', '77,85');
      await scriviIn(tester, 'Codice transazione', ' AUT 123456 ');
      await scriviIn(tester, 'Imposta', '14,04');
      await scriviIn(tester, 'Codice lotteria', 'ab12cd34');
      await scriviIn(tester, 'Nota', 'per il lavandino');
      await tocca(tester, find.text('Pagato con'));
      await tocca(tester, find.text('Contanti'));
      await tocca(tester, pulsante('Fatto'));

      expect(find.text('Tecnomat Bologna'), findsOneWidget);
      expect(find.text('n. 0412-0088'), findsOneWidget);
      // la somma si rifà qui; il codice 2D e i doppioni li sa solo il server, e questi dati non li ha ancora visti
      expect(find.text('La somma degli articoli torna'), findsOneWidget);
      expect(find.text('Totale, data e numero uguali al codice 2D'), findsNothing);
      expect(find.text('Hai cambiato dei dati: li ricontrollo quando confermi'), findsOneWidget);

      await tocca(tester, pulsante('Conferma €\u00A077,85'));
      final corpo = f.server.corpi.last;
      expect(
        {
          for (final k in const [
            'nome', 'indirizzo', 'partita_iva', 'numero', 'matricola', 'ora', 'totale', 'codice_lotteria', 'nota', //
            'pagamento', 'transazione',
          ])
            k: corpo[k],
        },
        {
          'nome': 'Tecnomat Bologna',
          'indirizzo': 'Via Nuova 1',
          'partita_iva': '00000000001',
          'numero': '0412-0088',
          'matricola': '99ABC000001',
          'ora': '09:05',
          'totale': 7785,
          'codice_lotteria': 'AB12CD34',
          'nota': 'per il lavandino',
          'pagamento': 'contanti',
          'transazione': 'AUT 123456',
        },
      );
      expect(corpo['iva'], [
        {'aliquota': '22', 'imponibile': 6910, 'imposta': 1404},
      ]);
    });

    group('R19: il codice di transazione', () {
      const manca = 'Manca il codice di transazione: è sulla ricevuta della carta';

      testWidgets('letto dalla ricevuta parte con la conferma, e si può togliere', (tester) async {
        final f = await apre(tester, tecnomat('tecnomat', {'transazione': 'AUT 123456, STAN 000123'}));
        expect(find.text(manca), findsNothing);
        await tocca(tester, find.text('Tutti i dati fiscali'));
        expect(find.text('AUT 123456, STAN 000123'), findsOneWidget);
        await tocca(tester, pulsante('Fatto'));
        await tocca(tester, pulsante('Conferma lo stesso'));
        expect(f.server.corpi.last, containsPair('transazione', 'AUT 123456, STAN 000123'));

        await tocca(tester, find.bySemanticsLabel('Correggi'));
        await tocca(tester, find.text('Tutti i dati fiscali'));
        await scriviIn(tester, 'Codice transazione', '');
        await tocca(tester, pulsante('Fatto'));
        await tocca(tester, pulsante('Conferma lo stesso'));
        expect(f.server.corpi.last, containsPair('transazione', null));
      });

      testWidgets('se manca lo dice dove si scrive, e basta scriverlo', (tester) async {
        await apre(tester, tecnomat());
        expect(find.text(manca), findsOneWidget);
        await tocca(tester, find.text(manca));
        await scriviIn(tester, 'Codice transazione', '654321');
        await tocca(tester, pulsante('Fatto'));
        expect(find.text(manca), findsNothing);
      });

      for (final (perche, campi) in <(String, Json)>[
        ('in contanti non ce n\'è uno', {'pagamento': 'contanti'}),
        ('la spesa al supermercato non si riporta indietro', {'categoria': 'alimentari'}),
      ]) {
        testWidgets('non lo chiede se $perche', (tester) async {
          await apre(tester, tecnomat('tecnomat', campi));
          expect(find.text('Tutti i dati fiscali'), findsOneWidget);
          expect(find.text(manca), findsNothing);
        });
      }

      testWidgets('in contanti la riga non c\'è, a meno che ci sia già scritto qualcosa', (tester) async {
        await apre(tester, tecnomat('tecnomat', {'pagamento': 'contanti'}), indirizzo: '$qui/dati');
        expect(find.text('Codice transazione'), findsNothing);
        await tocca(tester, find.text('Pagato con'));
        await tocca(tester, find.text('Carta'));
        await scriviIn(tester, 'Codice transazione', '654321');
        await tocca(tester, find.text('Pagato con'));
        await tocca(tester, find.text('Contanti'));
        expect(find.text('Codice transazione'), findsOneWidget, reason: 'se no non si potrebbe più togliere');
      });
    });

    testWidgets("un'aliquota si aggiunge e si toglie", (tester) async {
      final f = await apre(tester, tecnomat(), indirizzo: '$qui/dati');
      await tocca(tester, find.text('Aggiungi'));
      expect(find.text('Aliquota'), findsNWidgets(2));
      await tocca(tester, find.bySemanticsLabel(RegExp("Togli l'aliquota")).first);
      expect(find.text('Aliquota'), findsOneWidget);
      expect(f.server.corpi, isEmpty, reason: 'niente parte prima della conferma');
    });
  });

  group('R12: la somma non torna', () {
    testWidgets('si può confermare lo stesso, e vale il totale dello scontrino', (tester) async {
      final f = await apre(tester, tecnomat());
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(f.server.spese.values.single['importo'], 8430);
      expect(find.byType(SpesaPage), findsOneWidget);
    });
  });

  group('R13: è già registrato', () {
    testWidgets('non si può confermare: si apre quello, o si scarta questo', (tester) async {
      final f = await apre(tester, doppio());
      f.metti(confermato('primo'));
      expect(find.textContaining('Conferma'), findsNothing);
      await tocca(tester, pulsante('Apri quello'));
      expect(indirizzoDi(tester), '/scontrino/primo/spesa');
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(indirizzoDi(tester), qui);
      await tocca(tester, pulsante('Scarta questo'));
      expect(find.text('Scarti questo scontrino?'), findsOneWidget);
      await tocca(tester, pulsante('Scarta'));
      expect(f.server.scontrini['tecnomat']!['stato'], 'scartato');
      expect(f.server.scontrini['primo']!['stato'], 'confermato');
      expect(find.byType(MesePage), findsOneWidget);
    });

    const chiede = 'Può essere uno già registrato, il 3 gennaio', manca = 'Manca la risposta: è lo stesso scontrino?';
    final si = find.widgetWithText(Pillola, 'Sì, è lo stesso'), no = find.widgetWithText(Pillola, 'No, è un altro');

    /// Il server non è sicuro che sia «primo», che è già registrato: su questo il numero non si legge.
    Json forse() => tecnomat('tecnomat', {
      'numero': null,
      'articoli': [articolo(1, 'Colla', 5000), articolo(2, 'Profilo', 3430)],
      'controlli': [
        {'chiave': 'somma', 'esito': 'bene', 'frase': 'La somma degli articoli torna', 'altro': null},
        {'chiave': 'doppione', 'esito': 'manca', 'frase': chiede, 'altro': 'primo'},
      ],
    });

    inOgniMisura('se il server non è sicuro lo si chiede, e prima non si conferma', (tester, misura) async {
      final f = Fuori()
        ..metti(confermato('primo'))
        ..metti(forse());
      await f.apre(tester, qui);
      await conLeFoto(tester);
      expect(find.text('$chiede. È\u00A0lo stesso scontrino?'), findsOneWidget);
      expect(find.text('Tecnomat, €\u00A084,30, sabato 16 gennaio, 11:42, n.\u00A00412-0087'), findsOneWidget);
      expect(find.text(chiede), findsNothing, reason: 'lo dice già la domanda');
      expect(find.text(manca), findsOneWidget);
      expect(acceso(tester, 'Conferma €\u00A084,30'), isFalse);
      await foto(tester, 'controlla/26 è lo stesso $misura');
      await tocca(tester, no);
      expect(acceso(tester, 'Conferma €\u00A084,30'), isTrue);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(f.server.scontrini['tecnomat']!['stato'], 'confermato');
      expect(f.server.richieste.where((r) => r.contains('doppione')), isEmpty, reason: 'non si è corretto niente');
    });

    testWidgets('per rispondere si può guardare la foto dell\'altro', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()
        ..metti(confermato('primo'))
        ..metti(forse());
      await f.apre(tester, qui);
      await tocca(tester, find.text('Guarda la sua foto'));
      expect(indirizzoDi(tester), '/scontrino/primo/foto');
      await tocca(tester, find.bySemanticsLabel('Chiudi'));
      expect(find.text(manca), findsOneWidget);
    });

    testWidgets('se è lo stesso si scarta questo, come quando il server ne è sicuro', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()
        ..metti(confermato('primo'))
        ..metti(forse());
      await f.apre(tester, qui);
      await tocca(tester, si);
      expect(find.textContaining('Conferma'), findsNothing);
      expect(pulsante('Apri quello'), findsOneWidget);
      await tocca(tester, no); // ci si può ripensare
      expect(acceso(tester, 'Conferma €\u00A084,30'), isTrue);
      await tocca(tester, si);
      await tocca(tester, pulsante('Scarta questo'));
      await tocca(tester, pulsante('Scarta'));
      expect(f.server.scontrini['tecnomat']!['stato'], 'scartato');
    });

    testWidgets('se è un altro si chiede anche della spesa scritta a mano: una domanda alla volta', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()
        ..metti(confermato('primo'))
        ..metti(forse());
      final scritta = Spesa.daJson(spesaDi('nessuno')..['scontrino'] = null);
      await f.apre(
        tester,
        qui,
        mese: AsyncData(VistaMese(mese: gennaio, spese: [scritta], aggiornata: oggi)),
      );
      final laStessa = find.widgetWithText(Pillola, 'Sì, è la stessa');
      expect(laStessa, findsNothing);
      await tocca(tester, no);
      expect(laStessa, findsOneWidget);
      expect(find.text('Manca la risposta: è la stessa spesa?'), findsOneWidget);
      expect(no, findsOneWidget, reason: 'ci si può ancora ripensare');
      await tocca(tester, si);
      expect(laStessa, findsNothing);
      expect(pulsante('Apri quello'), findsOneWidget);
    });

    testWidgets('correggendone uno già confermato la domanda si vede, ma non ferma', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()
        ..metti(confermato('primo'))
        ..metti(confermato('tecnomat', {'numero': null, 'controlli': forse()['controlli']}));
      await f.apre(tester, qui);
      expect(no, findsOneWidget);
      expect(find.text('Tocca quello che vuoi correggere'), findsOneWidget);
      await tocca(tester, find.text('In detrazione'));
      expect(acceso(tester, 'Conferma €\u00A084,30'), isTrue);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(f.server.scontrini['tecnomat']!['detrazione'], isTrue);
      expect(f.server.richieste.where((r) => r.contains('doppione')), isEmpty);
    });

    /// Il numero, scritto in «Tutti i dati fiscali».
    Future<void> scriviIlNumero(WidgetTester tester, String numero) async {
      await tocca(tester, find.text('Tutti i dati fiscali'));
      await scriviIn(tester, 'Documento n.', numero);
      await tocca(tester, pulsante('Fatto'));
    }

    testWidgets('dopo aver corretto i dati lo si riguarda, prima di confermare', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()
        ..metti(confermato('primo'))
        ..metti(tecnomat());
      f.server.doppione = (d) => d['numero'] == '412-87'
          ? {'chiave': 'doppione', 'esito': 'male', 'frase': 'È già registrato, il 3 gennaio', 'altro': 'primo'}
          : ServerScontrini.mai;
      await f.apre(tester, qui);
      await scriviIlNumero(tester, '412-87');
      expect(find.text('Hai cambiato dei dati: li ricontrollo quando confermi'), findsOneWidget);
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(f.server.corpi.single, {
        'nome': 'Tecnomat',
        'partita_iva': '01234567897',
        'matricola': '99ABC012345',
        'numero': '412-87',
        'data': '2027-01-16',
        'ora': '11:42',
        'totale': 8430,
      });
      expect(f.server.scontrini['tecnomat']!['stato'], 'letto');
      expect(find.text('È già registrato, il 3 gennaio'), findsNWidgets(2), reason: 'tra i controlli e in fondo');
      expect(pulsante('Apri quello'), findsOneWidget);

      await scriviIlNumero(tester, '412-81'); // era letto male
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(f.server.scontrini['tecnomat']!['stato'], 'confermato');
      expect(f.server.scontrini['tecnomat']!['numero'], '412-81');
    });

    testWidgets('compilato a mano, può essere uno già registrato: la domanda arriva confermando', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()
        ..metti(confermato('primo'))
        ..metti(daCompilare({'numero': null, 'matricola': null}));
      f.server.doppione = (_) => {'chiave': 'doppione', 'esito': 'manca', 'frase': chiede, 'altro': 'primo'};
      await f.apre(tester, qui);
      await scriviIn(tester, 'Negozio', 'Tecnomat');
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(find.text(manca), findsOneWidget);
      expect(no.hitTestable(), findsOneWidget, reason: 'ci si è portati lì');
      expect(f.server.scontrini['tecnomat']!['stato'], 'letto');
      await tocca(tester, no);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(f.server.scontrini['tecnomat']!['stato'], 'confermato');
      expect(
        f.server.richieste.where((r) => r.contains('doppione')),
        hasLength(1),
        reason: 'non lo si chiede due volte',
      );
    });

    testWidgets('se la rete manca proprio lì si legge perché, e non si perde niente', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()..metti(tecnomat());
      await f.apre(tester, qui);
      await scriviIlNumero(tester, '412-81');
      f.server.guasto = (0, '');
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(find.textContaining('Il Raspberry non risponde'), findsOneWidget);
      f.server.guasto = null;
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(f.server.scontrini['tecnomat']!['numero'], '412-81');
    });

    testWidgets('con un server di prima, che non lo sa dire, si conferma come prima', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()..metti(tecnomat());
      f.server.doppione = null;
      await f.apre(tester, qui);
      await scriviIlNumero(tester, '412-81');
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(f.server.scontrini['tecnomat']!['stato'], 'confermato');
    });

    testWidgets('senza matricola e numero non si può sapere: si scrivono da lì', (tester) async {
      const frase = 'Senza la matricola e il numero non so se è già registrato';
      await apre(
        tester,
        tecnomat('tecnomat', {
          'matricola': null,
          'numero': null,
          'controlli': [
            {'chiave': 'doppione', 'esito': 'manca', 'frase': frase, 'altro': null},
          ],
        }),
      );
      expect(find.text(frase), findsOneWidget);
      await tocca(tester, find.text('Scrivili tu'));
      expect(find.byType(DatiPage), findsOneWidget);
    });

    testWidgets('se il server se ne accorge alla conferma, la frase resta sulla pagina', (tester) async {
      final f = await apre(tester, tecnomat());
      f.metti(confermato('primo'));
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(find.textContaining('Questo scontrino è già registrato'), findsOneWidget);
      expect(find.byType(ControllaPage), findsOneWidget);
    });
  });

  group('R14: «Dividi tra due»', () {
    testWidgets('ogni articolo va in uno dei due, e la somma delle due spese è il totale', (tester) async {
      final f = await apre(tester, tecnomat());
      await tocca(tester, find.text('Dividi tra due'));
      expect(find.text('Dividi con'), findsOneWidget);
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Bagno')), findsNothing);
      await tocca(tester, find.text('Garage').last);
      expect(acceso(tester, 'Conferma lo stesso'), isFalse, reason: 'nel Garage non è andato niente');
      // il profilo d'acciaio e il secchio vanno nel Garage
      await tocca(tester, find.text('Garage').at(1));
      await tocca(tester, find.text('Garage').at(3));
      expect(find.text('€\u00A057,40'), findsOneWidget, reason: 'la differenza va alla parte più grande');
      expect(find.text('€\u00A026,90'), findsOneWidget);
      await tocca(tester, pulsante('Conferma lo stesso'));
      final spese = {for (final s in f.server.spese.values) s['progetto']: s['importo']};
      expect(spese, {'bagno': 5740, 'garage': 2690});
      expect((f.server.corpi.last['parti'] as List<dynamic>).map((p) => (p as Json)['progetto']), ['bagno', 'garage']);
    });

    testWidgets('nessuna delle due parti può restare a zero', (tester) async {
      await apre(
        tester,
        tecnomat('tecnomat', {
          'totale': 2980,
          'articoli': [articolo(1, 'Colla', 2980), articolo(2, 'Omaggio', 0)],
        }),
      );
      await tocca(tester, find.text('Dividi tra due'));
      await tocca(tester, find.text('Garage').last);
      await tocca(tester, find.text('Garage').at(1));
      expect(find.text('Una delle due parti resta a zero: sposta qualche articolo'), findsOneWidget);
      expect(acceso(tester, 'Conferma €\u00A029,80'), isFalse);
    });

    testWidgets('ci si può ripensare', (tester) async {
      final f = await apre(tester, tecnomat());
      await tocca(tester, find.text('Dividi tra due'));
      await tocca(tester, find.text('Garage').last);
      await tocca(tester, find.text('Garage').first);
      await tocca(tester, find.text('Non dividere'));
      expect(find.text('Progetto'), findsOneWidget);
      await tocca(tester, pulsante('Conferma lo stesso'));
      expect(f.server.spese.values.single['importo'], 8430);
    });
  });

  group('R15: conferma', () {
    testWidgets('nascono le spese, e si va alla Spesa; tornando indietro c\'è il mese', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()..metti(tecnomat('s'));
      await f.apre(tester, '/');
      await tocca(tester, find.text('Tecnomat'));
      expect(indirizzoDi(tester), '/scontrino/s');
      await tocca(tester, find.bySemanticsLabel(RegExp('Un pezzo in più')));
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(f.server.richieste.last, contains('/scontrini/s'));
      final corpo = f.server.corpi.last;
      expect(corpo['parti'], [
        {'spesa': (corpo['parti'] as List<dynamic>).cast<Json>().single['spesa'], 'progetto': 'bagno'},
      ]);
      expect(
        (corpo['nome'], corpo['data'], corpo['totale'], corpo['progetto']),
        ('Tecnomat', '2027-01-16', 8430, 'bagno'),
      );
      expect(indirizzoDi(tester), '/scontrino/s/spesa');
      expect(find.text('Confermato: Tecnomat, €\u00A084,30'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(find.byType(MesePage), findsOneWidget);
    });

    testWidgets('se il server non risponde lo dice, quello che è scritto resta, e riprovando gli id sono gli stessi', (
      tester,
    ) async {
      final f = await apre(tester, tecnomat());
      await tocca(tester, find.bySemanticsLabel(RegExp('Un pezzo in più')));
      f.server.guasto = (0, '');
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(find.textContaining('Il Raspberry non risponde'), findsOneWidget);
      expect(find.text('2 × 6,45'), findsOneWidget);
      f.server.guasto = (400, 'Manca qualcosa');
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(find.text('Manca qualcosa'), findsOneWidget);
      f.server.guasto = null;
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(find.byType(SpesaPage), findsOneWidget);
    });

    testWidgets('senza negozio, totale o data dice che cosa manca, e si scrive lì', (tester) async {
      final f = await apre(tester, tecnomat('tecnomat', {'nome': null, 'totale': null, 'data': null}));
      expect(find.text('Manca il negozio'), findsOneWidget);
      await scriviIn(tester, 'Negozio', 'Tecnomat');
      expect(find.text('Manca il totale'), findsOneWidget);
      await scriviIn(tester, 'Totale', '77,85');
      expect(find.text('Manca la data'), findsOneWidget);
      expect(acceso(tester, 'Conferma €\u00A077,85'), isFalse);
      await tocca(tester, find.text('Quando'));
      await tocca(tester, find.text('15'));
      await tocca(tester, find.text('Fatto'));
      await tocca(tester, pulsante('Conferma €\u00A077,85'));
      expect((f.server.corpi.last['data'], f.server.corpi.last['totale']), ('2027-01-15', 7785));
    });
  });

  group('R16: si corregge uno già confermato', () {
    testWidgets('dalla Spesa alla Spesa, con le stesse spese', (tester) async {
      final f = await apre(tester, confermato(), indirizzo: '$qui/spesa');
      await tocca(tester, find.bySemanticsLabel('Correggi'));
      expect(indirizzoDi(tester), qui);
      expect(acceso(tester, 'Conferma €\u00A084,30'), isFalse, reason: 'non è cambiato niente');
      await tocca(tester, find.widgetWithText(Pillola, 'Garage'));
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(f.server.spese.keys, ['spesa-tecnomat']);
      expect(f.server.spese['spesa-tecnomat']!['progetto'], 'garage');
      expect(indirizzoDi(tester), '$qui/spesa');
      expect(find.text('Garage'), findsOneWidget);
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(find.byType(MesePage), findsOneWidget, reason: 'sotto c\'era una Spesa sola');
    });

    testWidgets('la versione che si manda è più nuova anche con l\'orologio indietro', (tester) async {
      final f = await apre(tester, confermato('tecnomat', {'modificato': 9999999999999}));
      await tocca(tester, find.widgetWithText(Pillola, 'Garage'));
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(f.server.corpi.last['modificato'], 10000000000000);
    });
  });

  group('R18: era già scritta a mano', () {
    const domanda = 'È\u00A0la stessa spesa?', manca = 'Manca la risposta: è la stessa spesa?';
    final si = find.widgetWithText(Pillola, 'Sì, è la stessa'), no = find.widgetWithText(Pillola, "No, è un'altra");

    /// Lo scontrino dei disegni, che torna: € 84,30 il 16 gennaio.
    Json torna([Json campi = const {}]) => tecnomat('tecnomat', {
      'articoli': [articolo(1, 'Colla', 5000), articolo(2, 'Profilo', 3430)],
      ...campi,
    });

    Spesa scritta({
      String id = 'mano',
      String descrizione = 'Piastrelle',
      int importo = 8430,
      int giorno = 14,
      String? scontrino,
      String? rimborsoDi,
    }) => Spesa.daJson({
      ...spesaDi('x', id: id, importo: importo, progetto: 'garage', rimborsoDi: rimborsoDi),
      'data': '2027-01-${'$giorno'.padLeft(2, '0')}',
      'descrizione': descrizione,
      'categoria': 'salute',
      'ambito': 'personale',
      'pagamento': 'contanti',
      'detrazione': true,
      'nota': 'per il muro',
      'scontrino': scontrino,
      'modificata': 1000,
    });

    Future<Fuori> con(
      WidgetTester tester,
      List<Spesa> spese, {
      Json? scontrino,
      FintaCoda? coda,
      Map<AnnoMese, AsyncValue<VistaMese>> altri = const {},
    }) async {
      final f = Fuori()..metti(scontrino ?? torna());
      for (final s in spese) {
        f.server.spese[s.id] = s.toJson();
      }
      await f.apre(
        tester,
        qui,
        mese: AsyncData(VistaMese(mese: gennaio, spese: spese)),
        altri: altri,
        coda: coda,
      );
      await assesta(tester);
      return f;
    }

    Json mandato(Fuori f) => f.server.corpi.last;
    Json parte(Fuori f) => (mandato(f)['parti'] as List<dynamic>).cast<Json>().single;

    inOgniMisura('la domanda, e la risposta', (tester, misura) async {
      await con(tester, [scritta()]);
      expect(find.text('Hai già scritto «Piastrelle», €\u00A084,30, il 14 gennaio. $domanda'), findsOneWidget);
      expect(find.text(manca), findsOneWidget);
      expect(acceso(tester, 'Conferma €\u00A084,30'), isFalse);
      await conLeFoto(tester);
      await foto(tester, 'controlla/24 già scritta $misura');
      await tocca(tester, si);
      expect(acceso(tester, 'Conferma €\u00A084,30'), isTrue);
      await foto(tester, 'controlla/25 è la stessa $misura');
    });

    testWidgets('«Sì»: lo scontrino diventa il suo, e il resto è come l\'aveva scritta', (tester) async {
      schermo(tester, telefono);
      final f = await con(tester, [scritta()]);
      await tocca(tester, si);
      expect(tester.widget<Pillola>(find.widgetWithText(Pillola, 'Garage')).scelta, isTrue);
      expect(find.text('Salute, personale'), findsOneWidget);
      expect(find.text('Tieni la carta fino al 31 dicembre 2042'), findsOneWidget, reason: 'era in detrazione');
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(parte(f), {'spesa': 'mano', 'progetto': 'garage'});
      final c = mandato(f);
      expect(
        (c['categoria'], c['ambito'], c['pagamento'], c['detrazione'], c['nota'], c['data']),
        ('salute', 'personale', 'carta', true, 'per il muro', '2027-01-16'), // il pagamento è stampato: vale quello
      );
      expect(f.server.spese.keys, ['mano'], reason: 'non ne nasce un\'altra');
      expect(f.server.spese['mano']!['descrizione'], 'Piastrelle');
      expect(f.server.spese['mano']!['scontrino'], 'tecnomat');
      expect(indirizzoDi(tester), '$qui/spesa');
    });

    testWidgets('«Sì», ma quello che si era già cambiato qui resta', (tester) async {
      schermo(tester, telefono);
      final f = await con(tester, [scritta()]);
      await tocca(tester, find.widgetWithText(Pillola, 'Nessuno'));
      await tocca(tester, find.text('In detrazione'));
      await tocca(tester, find.text('In detrazione'));
      await tocca(tester, si);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(parte(f), {'spesa': 'mano', 'progetto': null});
      expect((mandato(f)['categoria'], mandato(f)['nota']), ('salute', 'per il muro'));
    });

    testWidgets('quello che si cambia dopo aver risposto vale, anche se è quello che c\'era prima', (tester) async {
      schermo(tester, telefono);
      final f = await con(tester, [scritta()]);
      await tocca(tester, si);
      await tocca(tester, find.widgetWithText(Pillola, 'Bagno'));
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(parte(f), {'spesa': 'mano', 'progetto': 'bagno'});
      expect(mandato(f)['ambito'], 'casa', reason: 'un lavoro di casa');
    });

    testWidgets('«No»: come sempre, e sono due spese', (tester) async {
      schermo(tester, telefono);
      final f = await con(tester, [scritta()]);
      await tocca(tester, no);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(parte(f)['spesa'], isNot('mano'));
      expect((parte(f)['progetto'], mandato(f)['categoria'], mandato(f)['pagamento']), ('bagno', 'casa', 'carta'));
      expect(f.server.spese, hasLength(2));
    });

    testWidgets('si può cambiare risposta', (tester) async {
      schermo(tester, telefono);
      final f = await con(tester, [scritta()]);
      await tocca(tester, si);
      await tocca(tester, no);
      expect(find.text('Casa e lavori, di casa'), findsOneWidget);
      expect(tester.widget<Pillola>(find.widgetWithText(Pillola, 'Bagno')).scelta, isTrue);
      await tocca(tester, si);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(parte(f)['spesa'], 'mano');
    });

    testWidgets('non c\'è domanda se importo o giorno sono altri, se è un rimborso, o se ha già il suo scontrino', (
      tester,
    ) async {
      schermo(tester, telefono);
      final f = await con(tester, [
        scritta(id: 'a', importo: 8431),
        scritta(id: 'b', giorno: 12),
        scritta(id: 'c', scontrino: 'altro'),
        scritta(id: 'd', rimborsoDi: 'a'),
      ]);
      expect(find.textContaining(domanda), findsNothing);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(f.server.corpi, hasLength(1));
    });

    testWidgets('tra due si chiede della più vicina', (tester) async {
      schermo(tester, telefono);
      final f = await con(tester, [
        scritta(id: 'lontana', descrizione: 'Colla', giorno: 13),
        scritta(id: 'vicina', descrizione: 'Profili', giorno: 15),
        scritta(id: 'media', descrizione: 'Vernice', giorno: 14),
      ]);
      expect(find.textContaining('«Profili»'), findsOneWidget);
      expect(si, findsOneWidget);
      await tocca(tester, si);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(parte(f)['spesa'], 'vicina');
    });

    testWidgets('cambiando l\'importo spariscono la domanda e la risposta, e quello che si era preso da lei', (
      tester,
    ) async {
      schermo(tester, telefono);
      final f = await con(tester, [scritta()], scontrino: daCompilare({'nome': 'Tecnomat'}));
      expect(find.textContaining(domanda), findsOneWidget, reason: 'totale e giorno si sanno dal codice 2D');
      await tocca(tester, si);
      expect(tester.widget<Pillola>(find.widgetWithText(Pillola, 'Garage')).scelta, isTrue);
      await scriviIn(tester, 'Totale', '84,00');
      expect(find.textContaining(domanda), findsNothing);
      expect(tester.widget<Pillola>(find.widgetWithText(Pillola, 'Nessuno')).scelta, isTrue);
      expect(acceso(tester, 'Conferma €\u00A084,00'), isTrue);

      await scriviIn(tester, 'Totale', '84,30');
      expect(find.text(manca), findsOneWidget, reason: 'si chiede da capo');
      await scriviIn(tester, 'Totale', '84,00');
      await tocca(tester, pulsante('Conferma €\u00A084,00'));
      expect(parte(f)['spesa'], isNot('mano'));
      expect((parte(f)['progetto'], mandato(f)['nota'], mandato(f)['detrazione']), (null, '', false));
    });

    testWidgets('anche se è ancora in coda: prima parte lei', (tester) async {
      schermo(tester, telefono);
      final coda = FintaCoda([Operazione(n: 1, dopo: scritta())]);
      final f = await con(tester, const [], coda: coda);
      expect(find.textContaining('«Piastrelle»'), findsOneWidget);
      await tocca(tester, si);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(coda.chiamate, ['invia', 'scarta mano']);
      expect(parte(f)['spesa'], 'mano');
    });

    testWidgets('si guarda anche nel mese prima, e finché non arriva si aspetta', (tester) async {
      schermo(tester, telefono);
      Json inizioMese() => torna({'data': '2027-01-02'});
      final diDicembre = Spesa.daJson({...scritta().toJson(), 'data': '2026-12-30'});
      await con(tester, const [], scontrino: inizioMese(), altri: {dicembre: const AsyncLoading()});
      expect(find.text("Guardo se l'avevi già scritta…"), findsOneWidget);
      expect(acceso(tester, 'Conferma €\u00A084,30'), isFalse);
      await tester.pumpWidget(const SizedBox());

      final f = await con(
        tester,
        const [],
        scontrino: inizioMese(),
        altri: {
          dicembre: AsyncData(VistaMese(mese: dicembre, spese: [diDicembre])),
        },
      );
      expect(find.textContaining('il 30 dicembre'), findsOneWidget);
      await tocca(tester, si);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(parte(f)['spesa'], 'mano');
      await tester.pumpWidget(const SizedBox());

      // il mese non arriva: non è un motivo per non confermare
      const niente = AsyncError<VistaMese>(
        ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde'),
        StackTrace.empty,
      );
      await con(tester, const [], scontrino: inizioMese(), altri: {dicembre: niente});
      expect(acceso(tester, 'Conferma €\u00A084,30'), isTrue);
    });

    testWidgets('diviso tra due, la spesa scritta a mano è quella del primo progetto', (tester) async {
      schermo(tester, telefono);
      final f = await con(tester, [scritta()]);
      await tocca(tester, find.text('Dividi tra due'));
      await tocca(tester, find.text('Garage').last);
      await tocca(tester, find.text('Garage').at(1));
      await tocca(tester, si);
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      final parti = (mandato(f)['parti'] as List<dynamic>).cast<Json>();
      expect([for (final p in parti) p['progetto']], ['bagno', 'garage'], reason: 'i progetti restano due');
      expect(parti.first['spesa'], 'mano');
      expect(f.server.spese, hasLength(2));
    });

    testWidgets('non si chiede correggendone uno confermato, né se è un doppione', (tester) async {
      schermo(tester, telefono);
      final confermatoGia = confermato(), prima = scritta();
      await con(tester, [prima], scontrino: confermatoGia);
      expect(find.textContaining(domanda), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await con(
        tester,
        [prima],
        scontrino: torna({
          'controlli': [
            {'chiave': 'doppione', 'esito': 'male', 'frase': 'È già registrato, il 14 gennaio', 'altro': 'altro'},
          ],
        }),
      );
      expect(find.textContaining(domanda), findsNothing);
      expect(pulsante('Apri quello'), findsOneWidget);
    });

    testWidgets('andandosene dopo aver risposto chiede: non è ancora fatto', (tester) async {
      schermo(tester, telefono);
      await con(tester, [scritta()]);
      await tocca(tester, no);
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(find.text('Lasci perdere le correzioni?'), findsOneWidget);
    });
  });

  group('R17: si scarta', () {
    testWidgets('chiede prima; da confermare sparisce e basta', (tester) async {
      final f = await apre(tester, tecnomat());
      await tocca(tester, find.bySemanticsLabel('Scarta lo scontrino'));
      expect(find.textContaining('Non diventa una spesa'), findsOneWidget);
      await foto(tester, 'controlla/21 scartare 390x844');
      await tocca(tester, pulsante('Tienilo'));
      expect(f.server.scontrini['tecnomat']!['stato'], 'letto');
      await tocca(tester, find.bySemanticsLabel('Scarta lo scontrino'));
      await tocca(tester, pulsante('Scarta'));
      expect(f.server.richieste.last, 'DELETE /scontrini/tecnomat');
      expect(find.text('Scartato: Tecnomat, €\u00A084,30'), findsOneWidget);
      expect(find.byType(MesePage), findsOneWidget);
    });

    testWidgets('da confermato dice che se ne vanno anche le spese, e torna al mese', (tester) async {
      final f = await apre(tester, confermato(), indirizzo: '$qui/spesa');
      await tocca(tester, find.bySemanticsLabel('Correggi'));
      await tocca(tester, find.bySemanticsLabel('Scarta lo scontrino'));
      expect(find.textContaining('Con lui se ne va la sua spesa. Non si può tornare indietro.'), findsOneWidget);
      await tocca(tester, pulsante('Toglilo'));
      expect(f.server.spese, isEmpty);
      expect(indirizzoDi(tester), '/');
    });
  });

  group('R7: si compila a mano', () {
    testWidgets('bastano negozio, totale e giorno; la categoria si capisce dal nome', (tester) async {
      final f = await apre(tester, daCompilare({'data': null, 'totale': null}));
      expect(find.text('oggi, sabato 16 gennaio'), findsOneWidget, reason: 'il giorno in cui l\'ha fotografato');
      expect(find.text('Manca il negozio'), findsOneWidget);
      await scriviIn(tester, 'Negozio', 'Conad');
      await scriviIn(tester, 'Totale', '42,7');
      expect(find.text('42,70'), findsNothing, reason: 'mentre si scrive non si tocca');
      await tocca(tester, pulsante('Conferma €\u00A042,70'));
      final corpo = f.server.corpi.last;
      expect(
        (corpo['nome'], corpo['totale'], corpo['data'], corpo['categoria'], corpo['ambito'], corpo['pagamento']),
        ('Conad', 4270, '2027-01-16', 'alimentari', 'casa', 'carta'),
      );
      expect(corpo['articoli'], isEmpty);
    });

    testWidgets('gli articoli si aggiungono, e allora la somma conta', (tester) async {
      await apre(tester, daCompilare());
      expect(find.text('Senza articoli vale il totale'), findsOneWidget);
      await scriviIn(tester, 'Negozio', 'Tecnomat');
      await tocca(tester, find.text('Aggiungi un articolo'));
      final campi = find.descendant(of: find.byType(BottomSheet), matching: find.byType(TextField));
      await tester.enterText(campi.at(0), 'Colla');
      await tester.enterText(campi.at(3), '84,30');
      await tocca(tester, find.text('Fatto'));
      expect(find.text('Un articolo'), findsOneWidget);
      expect(find.text('La somma degli articoli torna'), findsOneWidget);
    });
  });

  testWidgets('R7: se la lettura ha rinunciato dice perché, e si può farla riprovare', (tester) async {
    final f = await apre(tester, daCompilare({'errore': 'La chiave del servizio di lettura non va bene'}));
    expect(find.text('Nessuno è riuscito a leggerlo. La chiave del servizio di lettura non va bene.'), findsOneWidget);
    await foto(tester, 'controlla/23 a mano, e perché 390x844');
    f.server.legge = (_) => tecnomat();
    await tocca(tester, find.text('Riprova la lettura'));
    expect(f.server.richieste, contains('POST $qui/leggi'.replaceFirst('/scontrino/', '/scontrini/')));
    expect(find.text('Sei articoli'), findsOneWidget);
  });

  group('R5, R6 e R8: non è ancora stato letto', () {
    Json inLettura([Json campi = const {}]) => tecnomat('tecnomat', {
      'stato': 'da_leggere',
      'lettura': 'attesa',
      'nome': null,
      'totale': null,
      'articoli': <Json>[],
      ...campi,
    });
    int letture(Fuori f) => f.server.richieste.where((r) => r == 'GET /scontrini/tecnomat').length;

    testWidgets('si guarda qualche volta subito e poi di rado, e mai con l\'app nascosta', (tester) async {
      final f = await apre(tester, inLettura());
      expect(letture(f), 1);
      final quando = <int>[];
      for (var s = 1; s <= 700; s++) {
        final prima = letture(f);
        await tester.pump(const Duration(seconds: 1));
        if (letture(f) > prima) quando.add(s);
      }
      expect(quando, [2, 5, 10, 18, 31, 51, 81, 141, 261, 561]);

      await nascondi(tester, true);
      await tester.pump(const Duration(hours: 1));
      expect(letture(f), 11, reason: 'nessuno la sta guardando');
      await nascondi(tester, false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(letture(f), 12, reason: 'chi torna vuole sapere adesso');
    });

    testWidgets('quando è letto si controlla, senza toccare niente', (tester) async {
      final f = await apre(tester, inLettura());
      f.server.scontrini['tecnomat'] = tecnomat();
      await tester.pump(const Duration(seconds: 2));
      await assesta(tester);
      expect(find.text('Sei articoli'), findsOneWidget);
      final dopo = letture(f);
      await tester.pump(const Duration(minutes: 5));
      expect(letture(f), dopo, reason: 'non c\'è più niente da seguire');
    });

    testWidgets('intanto si può compilare a mano, e la lettura che arriva dopo non tocca quello che è scritto', (
      tester,
    ) async {
      final f = await apre(tester, inLettura());
      await tocca(tester, pulsante('Compila a mano'));
      await scriviIn(tester, 'Negozio', 'Ferramenta Rossi');
      await scriviIn(tester, 'Totale', '10');
      f.server.scontrini['tecnomat'] = tecnomat();
      await tester.pump(const Duration(minutes: 2));
      await assesta(tester);
      await tocca(tester, pulsante('Conferma €\u00A010,00'));
      expect((f.server.corpi.last['nome'], f.server.corpi.last['totale']), ('Ferramenta Rossi', 1000));
    });

    testWidgets('se la lettura non risponde si riprova anche subito', (tester) async {
      final f = await apre(tester, inLettura({'errore': 'Il servizio di lettura non risponde: riprovo tra 5 minuti'}));
      expect(find.textContaining('riprovo tra 5 minuti. Intanto puoi compilarlo a mano.'), findsOneWidget);
      f.server.legge = (_) => tecnomat();
      await tocca(tester, pulsante('Riprova adesso'));
      expect(f.server.richieste.last, contains('/scontrini/tecnomat'));
      expect(f.server.richieste, contains('POST /scontrini/tecnomat/leggi'));
      expect(find.text('Sei articoli'), findsOneWidget);
    });
  });

  group('R9: illeggibile', () {
    Json rotto() => tecnomat('tecnomat', {
      'stato': 'illeggibile',
      'errore': 'Non mi sembra uno scontrino.',
      'nome': null,
      'articoli': <Json>[],
    });

    testWidgets('«Rifai la foto» apre subito la fotocamera, e quella nuova prende il posto della vecchia', (
      tester,
    ) async {
      final f = await apre(tester, rotto());
      f.scelte.add(fotoScelta());
      await tocca(tester, pulsante('Rifai la foto'));
      expect(f.aperte, ['fotocamera']);
      expect(find.byType(ScattaPage), findsOneWidget);
      expect(tester.widget<Pillola>(find.widgetWithText(Pillola, 'Bagno')).scelta, isTrue, reason: 'era già scelto');
      await tocca(tester, pulsante('Va bene'));
      await assesta(tester);
      expect(f.server.scontrini['tecnomat']!['stato'], 'scartato');
      expect(f.server.scontrini.values.last['stato'], 'da_leggere');
      expect(f.server.scontrini.values.last['progetto'], 'bagno');
    });

    testWidgets('anche se nessuno ha saputo leggerlo le tre strade ci sono', (tester) async {
      await apre(tester, rotto()..['lettura'] = 'mano');
      for (final strada in ['Rifai la foto', 'Compila a mano', 'Scarta']) {
        expect(pulsante(strada), findsOneWidget);
      }
    });

    testWidgets('si compila a mano, o si scarta', (tester) async {
      final f = await apre(tester, rotto());
      expect(find.textContaining('Non mi sembra uno scontrino. Rifai la foto'), findsOneWidget);
      await tocca(tester, pulsante('Compila a mano'));
      expect(find.byType(VistaFoto), findsOneWidget);
      await scriviIn(tester, 'Negozio', 'Tecnomat');
      await tocca(tester, pulsante('Conferma €\u00A084,30'));
      expect(f.server.scontrini['tecnomat']!['stato'], 'confermato');

      await tester.pumpWidget(const SizedBox());
      final g = await apre(tester, rotto());
      await tocca(tester, pulsante('Scarta'));
      await tocca(tester, pulsante('Scarta').last);
      expect(g.server.scontrini['tecnomat']!['stato'], 'scartato');
    });
  });

  group('uscire', () {
    testWidgets('con delle correzioni chiede; in evidenza c\'è continuare', (tester) async {
      await apre(tester, tecnomat());
      await tocca(tester, find.widgetWithText(Pillola, 'Garage'));
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(find.text('Lasci perdere le correzioni?'), findsOneWidget);
      await foto(tester, 'controlla/22 uscire 390x844');
      expect(tester.widget<Pulsante>(pulsante('Continua a controllare')).primario, isTrue);
      await tocca(tester, pulsante('Continua a controllare'));
      expect(tester.widget<Pillola>(find.widgetWithText(Pillola, 'Garage')).scelta, isTrue);
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      await tocca(tester, pulsante('Lascia perdere'));
      expect(find.byType(MesePage), findsOneWidget);
    });

    testWidgets('anche con «indietro» del browser', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()..metti(tecnomat('s'));
      await f.apre(tester, '/');
      await tocca(tester, find.text('Tecnomat'));
      await tocca(tester, find.widgetWithText(Pillola, 'Garage'));
      await indietroDelBrowser(tester, '/');
      expect(find.text('Lasci perdere le correzioni?'), findsOneWidget);
      await tocca(tester, pulsante('Continua a controllare'));
      expect(find.byType(ControllaPage), findsOneWidget);
    });

    testWidgets('senza averlo toccato non chiede niente, e nemmeno se si è tornati a com\'era', (tester) async {
      await apre(tester, tecnomat());
      await tocca(tester, find.widgetWithText(Pillola, 'Garage'));
      await tocca(tester, find.widgetWithText(Pillola, 'Bagno'));
      await tocca(tester, find.bySemanticsLabel('Indietro'));
      expect(find.byType(MesePage), findsOneWidget);
    });

    testWidgets('A5: se la sessione scade le correzioni si ritrovano dopo essere rientrati', (tester) async {
      schermo(tester, telefono);
      final f = Fuori()..metti(tecnomat()), sessione = FintaSessione(Future.value(io));
      await f.apre(tester, qui, sessione: sessione);
      await tocca(tester, find.widgetWithText(Pillola, 'Garage'));
      sessione.scade();
      await assesta(tester);
      expect(find.byType(ControllaPage), findsNothing);
      expect(find.text('Lasci perdere le correzioni?'), findsNothing, reason: 'non è lui che se ne va');
      unawaited(sessione.entra('prova@casa.test', 'inventata'));
      await tester.pump(const Duration(milliseconds: 300));
      await assesta(tester);
      expect(indirizzoDi(tester), qui);
      expect(tester.widget<Pillola>(find.widgetWithText(Pillola, 'Garage')).scelta, isTrue);
    });
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    for (final (s, indirizzo) in [
      (tecnomat(), qui),
      (daCompilare(), qui),
      (doppio(), qui),
      (tecnomat(), '$qui/dati'),
      (tecnomat('tecnomat', {'stato': 'illeggibile'}), qui),
    ]) {
      await apre(tester, s, indirizzo: indirizzo);
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline), reason: '$indirizzo ${s['stato']}');
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: '$indirizzo ${s['stato']}');
      await tester.pumpWidget(const SizedBox());
    }
    semantica.dispose();
  });
}

Json doppio() => tecnomat('tecnomat', {
  'controlli': [
    {'chiave': 'somma', 'esito': 'male', 'frase': 'Mancano € 6,45 negli articoli', 'altro': null},
    {'chiave': 'codice', 'esito': 'bene', 'frase': 'Totale, data e numero uguali al codice 2D', 'altro': null},
    {'chiave': 'doppione', 'esito': 'male', 'frase': 'È già registrato, il 3 gennaio', 'altro': 'primo'},
  ],
});
