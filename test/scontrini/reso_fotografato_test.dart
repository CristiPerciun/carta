// Lo scontrino che il negozio dà quando si rende qualcosa, fotografato: si trova quello d'acquisto, si segnano gli articoli resi, e
// per il resto quello vale ancora.
import 'package:carta/comune/parti.dart';
import 'package:carta/mese/attesa.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/mese/mese_page.dart';
import 'package:carta/scontrini/controlla_page.dart';
import 'package:carta/scontrini/reso_page.dart';
import 'package:carta/scontrini/spesa_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attrezzi_scontrini.dart';

const telefono = Size(390, 844), foglio = '/scontrino/foglio';

Finder pulsante(String scritta) => find.widgetWithText(Pulsante, scritta);
bool scelto(WidgetTester tester, String articolo) => tester
    .widget<Casella>(
      find.descendant(
        of: find.ancestor(of: find.text(articolo), matching: find.byType(Row)).first,
        matching: find.byType(Casella),
      ),
    )
    .piena;

/// Uno degli scontrini da cui può venire: di suo «tecnomat», sicuro, con il profilo reso.
Json acquisto([Json campi = const {}]) => {
  'id': 'tecnomat',
  'stato': 'confermato',
  'nome': 'Tecnomat',
  'data': '2027-01-10',
  'ora': '11:42',
  'numero': '0412-0087',
  'totale': 8430,
  'sicuro': true,
  'righe': [
    {'riga': 2, 'quantita': 1000},
  ],
  'mancano': <Json>[],
  ...campi,
};

/// Quello d'acquisto, di qualche giorno prima del reso.
Json comprato([Json campi = const {}]) =>
    confermato('tecnomat', {'data': '2027-01-10', 'reso_entro': '2027-02-09', ...campi});

/// Lo scontrino del reso: il profilo, € 22,00.
Json reso(List<Json> acquisti, [Json campi = const {}]) => tecnomat('foglio', {
  'stato': 'illeggibile',
  'genere': 'reso',
  'errore': 'È lo scontrino di un reso, non di un acquisto: il rimborso si segna dalla spesa',
  'numero': '0415-0012',
  'data': '2027-01-15',
  'totale': 2200,
  'progetto': null,
  'articoli': [articolo(1, 'Profilo acciaio 2,7m', 2200)],
  'controlli': [
    {'chiave': 'doppione', 'esito': 'bene', 'frase': 'Mai segnato prima', 'altro': null},
  ],
  'reso': {'segnato': null, 'acquisti': acquisti},
  ...campi,
});

Future<Fuori> apre(WidgetTester tester, Json s, {Json? acquistato}) async {
  schermo(tester, telefono);
  final f = Fuori()
    ..metti(acquistato ?? comprato())
    ..metti(s);
  await f.apre(tester, foglio);
  await assesta(tester);
  return f;
}

void main() {
  setUpAll(preparaFoto);

  group('ci sta tutto:', () {
    inOgniMisura('E12 e E13: trovato, e gli articoli già scelti', (tester, misura) async {
      final f = Fuori()
        ..metti(comprato())
        ..metti(
          reso([
            acquisto({
              'mancano': [
                {'descrizione': 'Lampadario', 'gia_reso': false},
              ],
            }),
            acquisto({'id': 'altro', 'sicuro': false}),
          ]),
        );
      await f.apre(tester, foglio);
      await conLeFoto(tester);
      expect(find.text("Ho trovato lo scontrino d'acquisto"), findsOneWidget);
      await foto(tester, 'reso/01 trovato $misura');
      await tocca(tester, pulsante('Segna il reso'));
      await conLeFoto(tester);
      expect(scelto(tester, 'Profilo acciaio 2,7 m'), isTrue);
      expect(scelto(tester, 'Secchio 12 l'), isFalse);
      expect(find.textContaining('Per gli altri questo vale ancora'), findsOneWidget);
      expect(
        find.text('Profilo acciaio 2,7 m').hitTestable(),
        findsOneWidget,
        reason: 'si vede che cosa si sta per segnare',
      );
      await foto(tester, 'reso/02 gli articoli $misura');
    });

    inOgniMisura('E14: quale dei due, e nessuno', (tester, misura) async {
      final f = Fuori()
        ..metti(
          reso([
            acquisto({'sicuro': false}),
            acquisto({
              'id': 'altro',
              'sicuro': false,
              'data': '2027-01-03',
              'ora': null,
              'numero': null,
              'totale': 129990,
            }),
          ]),
        )
        ..metti(reso(const [], {'id': 'nessuno'}));
      await f.apre(tester, foglio);
      await conLeFoto(tester);
      expect(find.text('Di quale scontrino è il reso?'), findsOneWidget);
      await foto(tester, 'reso/03 quale $misura');
      await tester.pumpWidget(const SizedBox());
      await f.apre(tester, '/scontrino/nessuno');
      await conLeFoto(tester);
      expect(find.text("Non trovo lo scontrino d'acquisto"), findsOneWidget);
      await foto(tester, 'reso/04 nessuno $misura');
    });
  });

  testWidgets('E12: aspetta nel Mese con il suo nome, e da lì si segna', (tester) async {
    schermo(tester, telefono);
    final attesa = Attesa.daJson({
      'tipo': 'scontrino',
      'id': 'foglio',
      'titolo': 'Tecnomat',
      'importo': 2200,
      'data': '2027-01-15',
      'stato': 'illeggibile',
      'genere': 'reso',
    })!;
    expect(Attesa.daJson(attesa.toJson())!.diUnReso, isTrue, reason: 'si ricorda anche senza rete');
    final f = Fuori()
      ..metti(comprato())
      ..metti(reso([acquisto()]));
    await f.apre(
      tester,
      '/',
      mese: AsyncData(VistaMese(mese: gennaio, attese: [attesa], aggiornata: oggi)),
    );
    expect(find.text('Scontrino di un reso, da segnare'), findsOneWidget);
    await tocca(tester, find.text('Scontrino di un reso, da segnare'));
    expect(find.byType(ResoPage), findsOneWidget);
    await tocca(tester, pulsante('Segna il reso'));
    await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));

    final corpo = f.server.corpi.last;
    expect(corpo['righe'], [
      {'riga': 2, 'quantita': 1000},
    ]);
    expect(
      (corpo['importo'], corpo['data'], corpo['da']),
      (2200, '2027-01-15', 'foglio'),
      reason: 'il giorno del reso',
    );
    // Si resta sullo scontrino d'acquisto: quello reso è barrato, e per il resto vale ancora
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
    expect(find.text('Segnato il reso di €\u00A022,00'), findsOneWidget);
    expect(find.text('Puoi rendere fino al'), findsOneWidget);
    expect(pulsante('Ho reso qualcosa'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Profilo acciaio 2,7 m')).style!.decoration, TextDecoration.lineThrough);
    expect(tester.widget<Text>(find.text('Secchio 12 l')).style!.decoration, isNull);
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    expect(find.byType(MesePage), findsOneWidget, reason: 'il foglio è a posto, e non si ripassa di lì');
  });

  testWidgets('E13: quello che si è letto si corregge; il rimborso resta quello stampato', (tester) async {
    final f = await apre(tester, reso([acquisto()]));
    await tocca(tester, pulsante('Segna il reso'));
    await tocca(tester, find.text('Profilo acciaio 2,7 m'));
    expect(pulsante('Scegli gli articoli'), findsOneWidget);
    await tocca(tester, find.text('Secchio 12 l'));
    expect(find.text('Dai prezzi sarebbero €\u00A04,90. Correggi'), findsOneWidget);
    await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));
    expect(f.server.corpi.last['righe'], [
      {'riga': 5, 'quantita': 1000},
    ]);
    expect(f.server.corpi.last['importo'], 2200);
  });

  testWidgets('E13: il giorno del reso letto male non ferma niente: vale oggi', (tester) async {
    for (final sbagliato in const ['2027-01-02', '2072-01-15', null]) {
      final f = await apre(tester, reso([acquisto()], {'data': sbagliato}));
      await tocca(tester, pulsante('Segna il reso'));
      await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));
      expect(f.server.corpi.last['data'], '2027-01-16', reason: '$sbagliato');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('E13: «Annulla» torna al foglio, e non segna niente', (tester) async {
    final f = await apre(tester, reso([acquisto()]));
    await tocca(tester, pulsante('Segna il reso'));
    await tocca(tester, pulsante('Annulla'));
    expect(find.byType(ResoPage), findsOneWidget);
    expect(f.server.corpi, isEmpty);
    expect(f.server.scontrini['foglio']!['stato'], 'illeggibile');
  });

  testWidgets('E13: mai più pezzi di quanti ne restano, e si dice che cosa qui non si trova', (tester) async {
    final acquistato = comprato();
    (acquistato['articoli'] as List<dynamic>).cast<Json>().first['resi'] =
        1000; // dei due sacchi di colla uno è già reso
    await apre(
      tester,
      reso([
        acquisto({
          'righe': [
            {'riga': 1, 'quantita': 2000},
          ],
          'mancano': [
            {'descrizione': 'Lampadario', 'gia_reso': false},
            {'descrizione': 'Fugante', 'gia_reso': true},
          ],
        }),
      ]),
      acquistato: acquistato,
    );
    await tocca(tester, pulsante('Segna il reso'));
    expect(find.textContaining('«Fugante»: è già segnato. «Lampadario»: qui non c\'è.'), findsOneWidget);
    expect(scelto(tester, 'Colla piastrelle C2, 25 kg (2)'), isTrue);
    expect(find.text('Dai prezzi sarebbero €\u00A014,90. Correggi'), findsOneWidget);
  });

  testWidgets('E13: di uno scontrino senza articoli si conferma solo quanto', (tester) async {
    final f = await apre(
      tester,
      reso([
        acquisto({'righe': <Json>[]}),
      ]),
      acquistato: comprato({'articoli': <Json>[]}),
    );
    await tocca(tester, pulsante('Segna il reso'));
    expect(find.text('22,00'), findsOneWidget, reason: 'quello stampato è già scritto');
    await tocca(tester, find.text('Fatto'));
    expect((f.server.corpi.last['importo'], f.server.corpi.last['da']), (2200, 'foglio'));
  });

  testWidgets('E14: se non è quello proposto si sceglie tra gli altri', (tester) async {
    final f = await apre(
      tester,
      reso([
        acquisto({'id': 'sbagliato', 'numero': '0400-0001'}),
        acquisto({'sicuro': false}),
      ]),
    );
    f.metti(confermato('sbagliato'));
    expect(find.textContaining('n. 0412-0087'), findsNothing);
    await tocca(tester, find.text('È di un altro scontrino'));
    expect(find.text('Scegli quello giusto.'), findsOneWidget);
    await tocca(tester, find.textContaining('n. 0412-0087'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa?reso=foglio');
    expect(scelto(tester, 'Profilo acciaio 2,7 m'), isTrue);
  });

  testWidgets("E14: se l'acquisto aspetta ancora prima si conferma quello, e poi si segna", (tester) async {
    final f = await apre(
      tester,
      reso([
        acquisto({'stato': 'letto'}),
      ]),
      acquistato: tecnomat('tecnomat', {
        'articoli': [articolo(1, 'Colla', 6230), articolo(2, 'Profilo acciaio 2,7 m', 2200)],
      }),
    );
    expect(find.text("Lo scontrino d'acquisto aspetta ancora"), findsOneWidget);
    await tocca(tester, pulsante('Controllalo'));
    await tocca(tester, pulsante('Conferma €\u00A084,30'));
    expect(f.server.scontrini['tecnomat']!['stato'], 'confermato');
    // Si torna da soli al foglio, che adesso sa che si può andare avanti; e niente copre il suo pulsante
    expect(indirizzoDi(tester), foglio);
    expect(find.text("Ho trovato lo scontrino d'acquisto"), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tocca(tester, pulsante('Segna il reso'));
    expect(find.byType(SpesaPage), findsOneWidget);
    expect(scelto(tester, 'Profilo acciaio 2,7 m'), isTrue);
  });

  testWidgets('E15: lo stesso foglio due volte: si apre quello, o si scarta questo', (tester) async {
    final f = await apre(
      tester,
      reso(
        [acquisto()],
        {
          'controlli': [
            {
              'chiave': 'doppione',
              'esito': 'male',
              'frase': 'Questo reso è già segnato, il 20 gennaio',
              'altro': 'tecnomat',
            },
          ],
        },
      ),
    );
    expect(find.text('Questo reso è già segnato, il 20 gennaio'), findsOneWidget);
    expect(pulsante('Segna il reso'), findsNothing);
    await tocca(tester, pulsante('Apri quello'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
    await tocca(tester, find.bySemanticsLabel('Indietro'));
    await tocca(tester, pulsante('Scarta questo'));
    await tocca(tester, pulsante('Scarta'));
    expect(f.server.scontrini['foglio']!['stato'], 'scartato');
  });

  testWidgets('E15: se può essere uno già segnato lo si dice, e si può guardare', (tester) async {
    const frase = 'Può essere un reso già segnato, il 20 gennaio';
    await apre(
      tester,
      reso(
        [acquisto()],
        {
          'controlli': [
            {'chiave': 'doppione', 'esito': 'manca', 'frase': frase, 'altro': 'tecnomat'},
          ],
        },
      ),
    );
    expect(find.text('$frase: guardalo, prima di segnarlo.'), findsOneWidget);
    expect(pulsante('Segna il reso'), findsOneWidget, reason: 'lo sa solo chi ha il foglio in mano');
    await tocca(tester, find.text('Apri quello'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
  });

  testWidgets('E15: due foto dello stesso foglio, tutte e due da segnare: si apre l\'altra', (tester) async {
    final f = Fuori()
      ..metti(reso([acquisto()]))
      ..metti(
        reso(
          [acquisto()],
          {
            'id': 'seconda',
            'controlli': [
              {
                'chiave': 'doppione',
                'esito': 'male',
                'frase': 'Questo reso è già tra quelli da segnare, il 20 gennaio',
                'altro': 'foglio',
              },
            ],
          },
        ),
      );
    schermo(tester, telefono);
    await f.apre(tester, '/scontrino/seconda');
    await tocca(tester, pulsante('Apri quello'));
    expect(indirizzoDi(tester), foglio);
    expect(pulsante('Segna il reso'), findsOneWidget);
  });

  testWidgets('E15: aprendone uno già segnato, per esempio da un avviso, si va a quello che si era comprato', (
    tester,
  ) async {
    final f = await apre(
      tester,
      reso(const [], {
        'stato': 'scartato',
        'reso': {'segnato': 'tecnomat', 'acquisti': <Json>[]},
      }),
    );
    expect(find.text('Questo reso è già segnato'), findsOneWidget);
    await tocca(tester, pulsante('Apri lo scontrino'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
    // E un indirizzo rimasto da prima non propone di segnarlo di nuovo
    await tester.pumpWidget(const SizedBox());
    await f.apre(tester, '/scontrino/tecnomat/spesa?reso=foglio');
    expect(find.text('Sei articoli'), findsOneWidget);
  });

  testWidgets('se non era un reso si controlla come un acquisto', (tester) async {
    final f = await apre(tester, reso([acquisto()]));
    await tocca(tester, find.text('Non è un reso'));
    expect(find.text('Compila a mano'), findsOneWidget);
    expect(find.byType(ControllaPage), findsOneWidget);
    await tocca(tester, pulsante('Conferma €\u00A022,00'));
    expect(f.server.scontrini['foglio']!['stato'], 'confermato');
  });

  testWidgets('se non si riesce a scartarlo si legge perché', (tester) async {
    final f = await apre(tester, reso([acquisto()]));
    f.server.guasto = (500, 'Il Raspberry ha un problema. Riprova tra poco.');
    await tocca(tester, find.bySemanticsLabel('Scarta lo scontrino'));
    await tocca(tester, pulsante('Scarta'));
    expect(find.text('Il Raspberry ha un problema. Riprova tra poco.'), findsOneWidget);
    expect(f.server.scontrini['foglio']!['stato'], 'illeggibile');
  });

  testWidgets('se il server non risponde la scelta resta, e riprovando va', (tester) async {
    final f = await apre(tester, reso([acquisto()]));
    await tocca(tester, pulsante('Segna il reso'));
    f.server.guasto = (500, 'Il Raspberry ha un problema. Riprova tra poco.');
    await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));
    expect(find.text('Il Raspberry ha un problema. Riprova tra poco.'), findsOneWidget);
    f.server.guasto = null;
    await tocca(tester, pulsante('Segna il rimborso di €\u00A022,00'));
    expect(f.server.scontrini['foglio']!['stato'], 'scartato');
    expect(indirizzoDi(tester), '/scontrino/tecnomat/spesa');
  });

  testWidgets('quello che si tocca è grande abbastanza e ha un nome', (tester) async {
    final semantica = tester.ensureSemantics();
    await apre(
      tester,
      reso([
        acquisto(),
        acquisto({'id': 'altro', 'sicuro': false}),
      ]),
    );
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantica.dispose();
  });
}
