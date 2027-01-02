// K5: dalla ricerca lo scontrino si apre già sull'articolo che si cercava.
import 'dart:async';

import 'package:carta/comune/tema.dart';
import 'package:carta/scontrini/spesa_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'attrezzi_scontrini.dart';

const telefono = Size(390, 844);

/// Uno scontrino lungo: lo stucco è il nono di quattordici.
Json lungo() {
  const nomi = [
    'Rullo in lana 20 cm',
    'Carta vetrata, 10 fogli',
    'Nastro da imbianchino',
    'Vernice bianca 14 l',
    'Vaschetta per vernice',
    'Pennello piatto 50 mm',
    'Cerniera ottone',
    'Tasselli nylon 8 mm',
    'Stucco bianco 1 kg',
    'Viti 4×40, 100 pezzi',
    'Silicone sanitario',
    'Teli di plastica',
    'Guanti in nitrile',
    'Sacchi per macerie',
  ];
  return confermato('tecnomat', {
    'articoli': [
      for (final (i, nome) in nomi.indexed)
        <String, dynamic>{
          'riga': i + 1,
          'descrizione': nome,
          'quantita': 1000,
          'prezzo': null,
          'sconto': 0,
          'importo': 602,
          'iva': '22',
          'spesa': 'tecnomat',
          'resi': 0,
          'dubbio': null,
        },
    ],
  });
}

/// Il fondo della riga di un articolo.
Color? fondo(WidgetTester tester, String nome) =>
    tester.widgetList<Container>(find.ancestor(of: find.text(nome), matching: find.byType(Container))).first.color;

Future<Fuori> apre(WidgetTester tester, Json s, String domanda) async {
  final f = Fuori()..metti(s);
  await f.apre(tester, '/scontrino/tecnomat/spesa$domanda');
  return f;
}

void main() {
  setUpAll(preparaFoto);

  inOgniMisura('K5: si apre già lì, e si riconosce', (tester, misura) async {
    await apre(tester, lungo(), '?righe=9&cercavi=stucco');
    expect(find.text('Stucco bianco 1 kg').hitTestable(), findsOneWidget);
    expect(find.text('Cercavi «stucco»').hitTestable(), findsOneWidget);
    expect(fondo(tester, 'Stucco bianco 1 kg'), Sistem.riquadro);
    expect(fondo(tester, 'Cerniera ottone'), isNull);
    await foto(tester, 'spesa/20 trovato $misura');
  });

  testWidgets('non si vede mai la pagina che salta', (tester) async {
    schermo(tester, telefono);
    final f = Fuori()..metti(lungo());
    await f.apre(tester, '/');
    unawaited(
      GoRouter.of(tester.element(find.byType(Scaffold).last)).push('/scontrino/tecnomat/spesa?righe=9&cercavi=stucco'),
    );
    final stucco = find.text('Stucco bianco 1 kg');
    double opaca() => tester
        .widgetList<Opacity>(find.ancestor(of: stucco, matching: find.byType(Opacity)))
        .fold(1, (n, o) => n * o.opacity);
    // Quanto è lontano dal titolo della pagina: mentre la pagina sale si muovono insieme
    double dove() => tester.getTopLeft(stucco).dy - tester.getTopLeft(find.text('Tecnomat').last).dy;
    final visti = <double>{};
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
      if (stucco.evaluate().isNotEmpty && opaca() == 1) visti.add(dove().roundToDouble());
    }
    expect(visti, hasLength(1), reason: 'la prima volta che si vede è già al suo posto, e ci resta');
    await assesta(tester);
  });

  testWidgets('K8: se gli articoli sono più d\'uno si riconoscono tutti, e si parte dal primo', (tester) async {
    schermo(tester, telefono);
    await apre(tester, lungo(), '?righe=9,11&cercavi=stucco+silicone');
    expect(find.text('Cercavi «stucco silicone»'), findsNWidgets(2));
    expect(fondo(tester, 'Silicone sanitario'), Sistem.riquadro);
    expect(find.text('Stucco bianco 1 kg').hitTestable(), findsOneWidget);
  });

  testWidgets('se intanto quell\'articolo non c\'è più, o non si cercava niente, è la pagina di sempre', (
    tester,
  ) async {
    schermo(tester, telefono);
    for (final domanda in ['?righe=99&cercavi=stucco', '?righe=boh', '']) {
      await apre(tester, lungo(), domanda);
      expect(find.text('€\u00A084,30').hitTestable(), findsOneWidget, reason: domanda);
      expect(find.textContaining('Cercavi'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('scegliendo che cosa si è reso gli articoli tornano tutti uguali', (tester) async {
    schermo(tester, telefono);
    await apre(tester, lungo(), '?righe=9&cercavi=stucco');
    await tester.drag(find.byType(SpesaPage), const Offset(0, 3000));
    await assesta(tester);
    await tocca(tester, find.text('Ho reso qualcosa'));
    await tocca(tester, find.text("Non ce l'ho, scelgo gli articoli"));
    expect(find.textContaining('Cercavi', skipOffstage: false), findsNothing);
  });

  testWidgets('i documenti delle sue spese si aprono da qui', (tester) async {
    schermo(tester, telefono);
    final s = confermato('tecnomat', {
      'documenti': [
        {'id': 'ricevuta', 'genere': 'bonifico', 'nome': 'ricevuta banca.pdf', 'tipo': 'application/pdf', 'byte': 9},
      ],
    });
    await apre(tester, s, '');
    await tester.drag(find.byType(SpesaPage), const Offset(0, -3000));
    await assesta(tester);
    expect(find.text('Ricevuta della carta'), findsOneWidget);
    await tocca(tester, find.text('ricevuta banca.pdf'));
    expect(indirizzoDi(tester), '/scontrino/tecnomat/file/ricevuta');
    await tocca(tester, find.bySemanticsLabel('Chiudi'));
    expect(find.byType(SpesaPage), findsOneWidget);
  });
}
