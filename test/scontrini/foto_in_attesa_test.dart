// Quello che si vede della coda delle foto: la pillola del Mese e il foglio che la spiega.
import 'package:carta/comune/parti.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/scontrini/coda_foto.dart';
import 'package:carta/scontrini/parti_scontrino.dart';
import 'package:carta/spese/coda.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attrezzi_scontrini.dart';

class FintaCodaFoto extends CodaFotoNotifier {
  FintaCodaFoto(this.iniziale);

  final List<FotoInCoda> iniziale;
  final chiamate = <String>[];
  Object? guasto;

  @override
  List<FotoInCoda> build() => iniziale;

  @override
  Future<void> riprova(String id) async {
    chiamate.add('riprova $id');
    if (guasto != null) throw guasto!;
  }

  @override
  Future<void> scarta(String id) async {
    chiamate.add('scarta $id');
    if (guasto != null) throw guasto!;
    state = [
      for (final f in state)
        if (f.id != id) f,
    ];
  }

  @override
  Future<void> invia() async => chiamate.add('invia');

  void parteTutto() => state = const [];
}

FotoInCoda inCoda(
  String id, {
  int n = 1,
  List<String> tipi = const ['image/jpeg'],
  String? progetto,
  Set<int> arrivati = const {},
  bool partito = false,
  bool tolto = false,
  bool inViaggio = false,
  String? errore,
}) => FotoInCoda(
  n: n,
  id: id,
  tipi: tipi,
  progetto: progetto,
  modificato: 1800000000000,
  arrivati: arrivati,
  partito: partito,
  tolto: tolto,
  inViaggio: inViaggio,
  errore: errore,
);

final rifiutata = inCoda(
  'no',
  partito: true,
  progetto: 'bagno',
  errore: 'Questa foto è rovinata o incompleta: rifalla.',
);

Future<(FintaCodaFoto, FintaCoda)> apre(
  WidgetTester tester,
  List<FotoInCoda> foto, [
  List<Operazione> spese = const [],
]) async {
  final coda = FintaCodaFoto(foto), delleSpese = FintaCoda(spese);
  await apri(
    tester,
    coda: delleSpese,
    inoltre: [
      codaFotoProvider.overrideWith(() => coda),
      pezzoInCodaProvider.overrideWith((ref, quale) async => fotoFinta),
    ],
  );
  return (coda, delleSpese);
}

void main() {
  setUpAll(preparaFoto);

  inOgniMisura('C7: ci sta tutto, il foglio con spese e foto', (tester, misura) async {
    await apre(
      tester,
      [
        rifiutata,
        inCoda('a', n: 2, tipi: const ['image/jpeg', 'image/jpeg', 'image/jpeg'], arrivati: const {1}, inViaggio: true),
        inCoda('b', n: 3, progetto: 'garage'),
        inCoda('c', n: 4, tipi: const ['application/pdf', 'image/jpeg'], arrivati: const {1}),
        inCoda('d', n: 5, partito: true, tolto: true),
      ],
      [Operazione(n: 1, dopo: conad)],
    );
    await tocca(tester, find.bySemanticsLabel(RegExp('1 da sistemare')));
    await conLeFoto(tester);
    expect(find.text('Bagno · non è partito'), findsOneWidget);
    expect(find.text(rifiutata.errore!), findsOneWidget);
    expect(find.text('Sta partendo il pezzo 2 di 3'), findsOneWidget);
    expect(find.text('Garage · in attesa'), findsOneWidget);
    expect(find.text('In attesa, 1 di 2 già arrivato'), findsOneWidget);
    expect(find.text('Da scartare'), findsOneWidget);
    expect(find.textContaining('Partono da sole appena il Raspberry risponde'), findsOneWidget);
    await foto(tester, 'coda/01 spese e foto $misura');
    await tester.drag(find.byType(BottomSheet), const Offset(0, -3000));
    await assesta(tester);
    await foto(tester, 'coda/02 in fondo $misura');
  });

  testWidgets('la pillola conta le spese e le foto insieme', (tester) async {
    schermo(tester, const Size(390, 844));
    final (foto, spese) = await apre(tester, [inCoda('a'), inCoda('b', n: 2)], [Operazione(n: 1, dopo: conad)]);
    expect(find.text('3 da inviare'), findsOneWidget);
    spese.parteTutto();
    await assesta(tester);
    expect(find.text('2 da inviare'), findsOneWidget);
    foto.parteTutto();
    await assesta(tester);
    expect(find.textContaining('da inviare'), findsNothing);
  });

  testWidgets('«Prova adesso» prova con tutte e due le code, e partito tutto il foglio si chiude', (tester) async {
    schermo(tester, const Size(390, 844));
    final (foto, spese) = await apre(tester, [inCoda('a')], [Operazione(n: 1, dopo: conad)]);
    await tocca(tester, find.text('2 da inviare'));
    await tocca(tester, find.text('Prova adesso'));
    expect((foto.chiamate.single, spese.chiamate.single), ('invia', 'invia'));
    expect(find.text('Ancora niente: il Raspberry non risponde.'), findsOneWidget);
    foto.parteTutto();
    await assesta(tester);
    expect(find.text('Prova adesso'), findsOneWidget, reason: 'manca ancora la spesa');
    spese.parteTutto();
    await assesta(tester);
    expect(find.text('Prova adesso'), findsNothing);
  });

  testWidgets('C4: una rifiutata si riprova o si scarta, e scartarla chiede prima', (tester) async {
    schermo(tester, const Size(390, 844));
    final (foto, _) = await apre(tester, [rifiutata]);
    await tocca(tester, find.text('1 da sistemare'));
    await tocca(tester, find.text('Riprova'));
    expect(foto.chiamate, ['riprova no']);
    await tocca(tester, find.text('Scarta'));
    expect(find.text('Butti via questo scontrino?'), findsOneWidget);
    expect(find.textContaining('anche dal Raspberry se ci era già arrivata'), findsOneWidget);
    await tocca(tester, find.text('Tienilo'));
    expect(foto.chiamate, hasLength(1));
    await tocca(tester, find.text('Scarta'));
    await tocca(tester, find.text('Butta via'));
    expect(foto.chiamate.last, 'scarta no');
    expect(find.textContaining('da sistemare'), findsNothing);
  });

  testWidgets('anche una che aspetta si può scartare, e se intanto era arrivata lo dice', (tester) async {
    schermo(tester, const Size(390, 844));
    final (foto, _) = await apre(tester, [inCoda('a'), inCoda('b', n: 2)]);
    foto.guasto = const ErroreRete(TipoErrore.rifiutata, 'Era già arrivata: la trovi in «Ti aspettano».');
    await tocca(tester, find.text('2 da inviare'));
    await tocca(tester, find.bySemanticsLabel('Scarta').first);
    expect(find.textContaining('La foto è solo su questo telefono'), findsOneWidget);
    await tocca(tester, find.text('Butta via'));
    expect(find.textContaining('Era già arrivata'), findsOneWidget);
    expect(tester.widgetList<Miniatura>(find.byType(Miniatura)).length, 2);
  });

  testWidgets('dal vero: senza rete la foto aspetta nel foglio, e parte quando si preme «Prova adesso»', (
    tester,
  ) async {
    schermo(tester, const Size(390, 844));
    final f = Fuori()..scelte.add(fotoScelta());
    f.server.guasto = (0, '');
    final c = await f.apre(tester, '/');
    await tocca(tester, find.text('Scatta'));
    await tocca(tester, find.widgetWithText(Pillola, 'Bagno'));
    await tocca(tester, find.text('Va bene'));
    expect(find.text('1 da inviare'), findsOneWidget);
    await tocca(tester, find.text('1 da inviare'));
    await conLeFoto(tester);
    expect(find.text('Bagno · in attesa'), findsOneWidget);
    await foto(tester, 'coda/03 una foto in attesa 390x844');
    f.server.guasto = null;
    await tocca(tester, find.text('Prova adesso'));
    await assesta(tester);
    expect(find.text('Prova adesso'), findsNothing);
    expect(c.read(codaFotoProvider), isEmpty);
    expect(f.server.scontrini.values.single['progetto'], 'bagno');
  });
}
