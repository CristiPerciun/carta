// Un'app con dati inventati: ogni provano sostituisce quello che gli serve. Con CARTA_FOTO=cartella le prove
// lasciano lì una foto di quello che hanno visto.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:carta/accesso/sessione.dart';
import 'package:carta/app.dart';
import 'package:carta/comune/giorno.dart';
import 'package:carta/comune/oggi.dart';
import 'package:carta/mese/attesa.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/profilo/stato_server.dart';
import 'package:carta/progetti/progetto.dart';
import 'package:carta/spese/avvio.dart';
import 'package:carta/spese/coda.dart';
import 'package:carta/spese/spesa.dart';

/// Il giorno dei disegni.
final oggi = DateTime(2027, 1, 16);
const gennaio = AnnoMese(2027, 1), dicembre = AnnoMese(2026, 12);

const categorie = [
  Categoria(id: 'alimentari', nome: 'Alimentari', icona: 'carrello', colore: 2),
  Categoria(id: 'casa', nome: 'Casa e lavori', icona: 'martello', colore: 1),
  Categoria(id: 'bollette', nome: 'Bollette', icona: 'fulmine', colore: 4),
  Categoria(id: 'abbonamenti', nome: 'Abbonamenti', icona: 'ricorrente', colore: 3),
  Categoria(id: 'trasporti', nome: 'Trasporti', icona: 'auto', colore: 5),
  Categoria(id: 'fuori', nome: 'Fuori casa', icona: 'tazza', colore: 6),
  Categoria(id: 'salute', nome: 'Salute', icona: 'cuore', colore: 7),
  Categoria(id: 'persona', nome: 'Persona', icona: 'maglia', colore: 8),
  Categoria(id: 'altro', nome: 'Altro', icona: 'puntini'),
];

final bagno = Progetto(
  id: 'bagno',
  nome: 'Bagno',
  budget: 450000,
  speso: 139260,
  spese: 6,
  ultima: DateTime(2027, 1, 13),
);
const garage = Progetto(id: 'garage', nome: 'Garage', stato: StatoProgetto.daFare);
const terrazzo = Progetto(id: 'terrazzo', nome: 'Terrazzo', stato: StatoProgetto.finito, budget: 80000, speso: 76000);
final avvio = Avvio(categorie: categorie, progetti: [bagno, garage, terrazzo]);

Spesa spesa(
  String id,
  String descrizione,
  int importo, {
  DateTime? data,
  String categoria = 'alimentari',
  Ambito ambito = Ambito.casa,
  String? progetto,
  bool detrazione = false,
  String? rimborsoDi,
}) => Spesa(
  id: id,
  importo: importo,
  data: data ?? DateTime(2027, 1, 15),
  descrizione: descrizione,
  categoria: categoria,
  ambito: ambito,
  progetto: progetto,
  detrazione: detrazione,
  rimborsoDi: rimborsoDi,
  modificata: 1800000000000,
);

final conad = spesa('conad', 'Conad', 4250);
final bar = spesa('bar', 'Bar', 320, categoria: 'fuori', ambito: Ambito.personale);

/// Le nove spese dei disegni.
final spese = [
  conad,
  bar,
  spesa('benzina', 'Benzina', 5500, data: DateTime(2027, 1, 14), categoria: 'trasporti', ambito: Ambito.personale),
  spesa('lavabo', 'Mobile lavabo', 18900, data: DateTime(2027, 1, 13), categoria: 'casa', progetto: 'bagno'),
  spesa('internet', 'Internet', 2790, data: DateTime(2027, 1, 12), categoria: 'abbonamenti'),
  spesa('conad2', 'Conad', 6185, data: DateTime(2027, 1, 11)),
  spesa('farmacia', 'Farmacia', 1840, data: DateTime(2027, 1, 8), categoria: 'salute', ambito: Ambito.personale),
  spesa(
    'idraulico',
    'Idraulico',
    48000,
    data: DateTime(2027, 1, 7),
    categoria: 'casa',
    progetto: 'bagno',
    detrazione: true,
  ),
  spesa('palestra', 'Palestra', 4500, data: DateTime(2027, 1, 5), categoria: 'abbonamenti', ambito: Ambito.personale),
];

const fette = [
  Fetta(nome: 'Casa e lavori', importo: 66900, colore: 1),
  Fetta(nome: 'Alimentari', importo: 10435, colore: 2),
  Fetta(nome: 'Abbonamenti', importo: 7290, colore: 3),
  Fetta(nome: 'Altro', importo: 7660),
];

final attese = [
  Attesa(tipo: TipoAttesa.scontrino, id: 's', titolo: 'Tecnomat', importo: 8430, data: oggi),
  Attesa(tipo: TipoAttesa.scadenza, id: 'l', titolo: 'Luce', data: DateTime(2027, 1, 20)),
  Attesa(tipo: TipoAttesa.reso, id: 'p', titolo: 'Piastrelle', data: DateTime(2027, 1, 22)),
];

/// Il mese dei disegni.
final pieno = VistaMese(
  mese: gennaio,
  spese: spese,
  totale: 92285,
  confronto: 31145,
  stessoGiorno: true,
  fette: fette,
  attese: attese,
  aggiornata: DateTime(2027, 1, 16, 14, 5),
);

const io = Sessione(email: 'prova@casa.test', nome: 'Prova', token: 'inventato');

class FintaSessione extends SessioneNotifier {
  FintaSessione(this.iniziale, {this.rifiuto});

  final Future<Sessione?> iniziale;

  /// L'errore con cui risponde a chi prova a entrare.
  final Object? rifiuto;
  final provati = <(String, String)>[];

  @override
  Future<Sessione?> build() => iniziale;

  @override
  Future<void> entra(String email, String password) async {
    provati.add((email, password));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (rifiuto != null) throw rifiuto!;
    state = const AsyncData(io);
  }

  @override
  Future<void> esci() async => state = const AsyncData(null);

  void scade() => state = const AsyncData(null);
}

class FintaCoda extends CodaNotifier {
  FintaCoda([this.iniziale = const []]);

  final List<Operazione> iniziale;

  /// Se c'è, salvare non riesce.
  Object? guasto;
  final chiamate = <String>[];

  @override
  List<Operazione> build() => iniziale;

  @override
  Future<void> salva(Spesa spesa, {Spesa? prima}) async {
    chiamate.add('salva ${spesa.id}${prima == null ? '' : ' al posto di ${prima.importo}'}');
    if (guasto != null) throw guasto!;
    _metti(Operazione(n: state.length + 1, prima: prima, dopo: spesa));
  }

  @override
  Future<void> togli(Spesa spesa) async {
    chiamate.add('togli ${spesa.id}');
    if (guasto != null) throw guasto!;
    _metti(Operazione(n: state.length + 1, prima: spesa));
  }

  @override
  Future<void> scarta(String id) async {
    chiamate.add('scarta $id');
    if (guasto != null) throw guasto!;
    state = [
      for (final o in state)
        if (o.id != id) o,
    ];
  }

  @override
  Future<void> invia() async => chiamate.add('invia');

  void parteTutto() => state = const [];

  void _metti(Operazione nuova) => state = [
    for (final o in state)
      if (o.id != nuova.id) o,
    nuova,
  ];
}

/// Le misure in cui ogni pagina deve starci: due telefoni, il più piccolo, un computer, e le scritte ingrandite.
const misure = <(String, Size, double)>[
  ('390x844', Size(390, 844), 1),
  ('360x640', Size(360, 640), 1),
  ('320x568', Size(320, 568), 1),
  ('1280x800', Size(1280, 800), 1),
  ('390x844 grande', Size(390, 844), 1.5),
  ('360x640 grande', Size(360, 640), 1.5),
  ('320x568 grande', Size(320, 568), 1.5),
  ('1280x800 grande', Size(1280, 800), 1.5),
];

/// La stessa prova in ogni misura: una scritta che esce dal suo posto la fa fallire.
void inOgniMisura(String nome, Future<void> Function(WidgetTester tester, String misura) prova) {
  for (final (misura, grandezza, scritte) in misure) {
    testWidgets('$nome, $misura', (tester) async {
      schermo(tester, grandezza, scritte: scritte);
      await prova(tester, misura);
    });
  }
}

void schermo(WidgetTester tester, Size grandezza, {double scritte = 1}) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = grandezza * 2;
  tester.platformDispatcher.textScaleFactorTestValue = scritte;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

/// Tutta l'app, aperta a [indirizzo]. Quello che non si dice è come nei disegni; [inoltre] è quello che serve solo a una
/// parte, e sta accanto alle sue prove.
Future<ProviderContainer> apri(
  WidgetTester tester, {
  String indirizzo = '/',
  AsyncValue<VistaMese>? mese,
  Map<AnnoMese, AsyncValue<VistaMese>> altri = const {},
  AsyncValue<Avvio>? dati,
  FintaCoda? coda,
  FintaSessione? sessione,
  Future<void> Function(AnnoMese mese)? aggiorna,
  Future<StatoServer> Function()? stato,
  DateTime? giornoDiOggi,
  bool aspetta = true,
  List<Override> inoltre = const [],
}) async {
  tester.platformDispatcher.defaultRouteNameTestValue = indirizzo;
  addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        oggiProvider.overrideWithValue(giornoDiOggi ?? oggi),
        sessioneProvider.overrideWith(() => sessione ?? FintaSessione(Future.value(io))),
        avvioProvider.overrideWithValue(dati ?? AsyncData(avvio)),
        codaProvider.overrideWith(() => coda ?? FintaCoda()),
        vistaMeseProvider.overrideWith((ref, m) {
          final AsyncValue<VistaMese> v =
              (m == gennaio ? mese : null) ??
              altri[m] ??
              AsyncData(m == gennaio ? pieno : VistaMese(mese: m, aggiornata: oggi));
          final scritte = [
            for (final o in ref.watch(codaProvider))
              if (o.dopo != null && m.contiene(o.dopo!.data)) o.dopo!,
          ];
          return scritte.isEmpty || !v.hasValue ? v : AsyncData(_conQuesteInCima(v.requireValue, scritte));
        }),
        aggiornaProvider.overrideWithValue(aggiorna ?? (_) async {}),
        statoServerProvider.overrideWith((ref) => stato == null ? Future.value(statoBuono) : stato()),
        ...inoltre,
      ],
      child: const App(),
    ),
  );
  if (aspetta) await assesta(tester);
  return ProviderScope.containerOf(tester.element(find.byType(App)), listen: false);
}

/// La vista vera conta anche quello che è in coda; a questa basta mostrarlo.
VistaMese _conQuesteInCima(VistaMese v, List<Spesa> scritte) => VistaMese(
  mese: v.mese,
  spese: [
    ...scritte,
    for (final s in v.spese)
      if (!scritte.any((n) => n.id == s.id)) s,
  ],
  inPartenza: {for (final s in scritte) s.id},
  totale: v.totale,
  confronto: v.confronto,
  stessoGiorno: v.stessoGiorno,
  fette: v.fette,
  attese: v.attese,
  aggiornata: v.aggiornata,
  vecchia: v.vecchia,
);

final statoBuono = StatoServer(
  versione: '0.1.0',
  copiaAttiva: true,
  dove: 'cloud',
  ultima: DateTime(2027, 1, 16, 3, 12),
  prova: DateTime(2027, 1, 3, 3, 30),
  copie: 9,
);

/// Aspetta che sia tutto fermo, icone comprese: quelle si disegnano fuori dal tempo finto dei test.
Future<void> assesta(WidgetTester tester) async {
  for (var i = 0; i < 2; i++) {
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
  }
  await tester.pumpAndSettle();
}

/// L'indirizzo della pagina che si vede.
String indirizzoDi(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Scaffold).last)).state.uri.toString();

/// «Indietro» del browser, o il gesto dal bordo del telefono: la pagina cambia indirizzo da sola e poi lo dice all'app.
Future<void> indietroDelBrowser(WidgetTester tester, String indirizzo) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': indirizzo, 'state': null}),
    ),
    (_) {},
  );
  await assesta(tester);
}

/// Come sul computer: con la tastiera vera, Invio ed Esc.
void sulComputer() {
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
}

/// Tocca e aspetta che sia tutto fermo.
Future<void> tocca(WidgetTester tester, Finder che) async {
  await tester.ensureVisible(che);
  await tester.pumpAndSettle();
  await tester.tap(che);
  await assesta(tester);
}

/// Una foto di tutto lo schermo, se qualcuno la vuole.
Future<void> foto(WidgetTester tester, String nome) async {
  final cartella = Platform.environment['CARTA_FOTO'];
  if (cartella == null) return;
  var pezzo = tester.renderObject(find.byType(App));
  while (!pezzo.isRepaintBoundary) {
    pezzo = pezzo.parent!;
  }
  final strato = pezzo.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final immagine = await strato.toImage(pezzo.paintBounds);
    final byte = await immagine.toByteData(format: ui.ImageByteFormat.png);
    File('$cartella/$nome.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(byte!.buffer.asUint8List());
  });
}
