// Azioni a caso su un telefono, mentre il server va e viene, perde le risposte, si rompe, chiude la sessione, e l'app
// viene chiusa a metà di qualunque cosa. A ogni cambiamento di stato, anche a quelli che durano un attimo, i totali
// devono essere quelli che ha voluto chi scrive: mai una spesa di meno, mai una contata due volte.
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import 'banco.dart';

const mesiProvati = [dicembre, gennaio, febbraio];

/// Quello che ha voluto chi scrive. Ogni versione ha una descrizione sua, che la fa riconoscere anche se una spesa
/// rimessa ha preso un altro id.
typedef Voluto = Map<String, Spesa>;

class Prova {
  Prova(this.async, this.server, this.seme) : caso = Random(seme) {
    server
      ..mettiProgetto('p', 'Bagno', budget: 100000)
      ..mettiProgetto('q', 'Garage');
    apri();
  }

  final FakeAsync async;
  final ServerFinto server;
  final int seme;
  final Random caso;
  late Telefono t;
  var numero = 0;

  /// Con i rimborsi lo speso dei progetti può restare indietro mentre non si sa se una spesa è stata tolta: in queste
  /// storie si guarda solo alla fine.
  bool get conRimborsi => seme.isOdd;

  /// Mentre un'azione è in corso valgono sia prima sia dopo.
  List<Voluto> ammessi = [{}];
  Voluto get voluto => ammessi.last;

  /// Quelle tolte da poco, che si possono rimettere, con i rimborsi andati via insieme.
  final tolte = <(Spesa, List<Spesa>)>[];
  final storia = <String>[];

  void apri([DepositoCapriccioso? deposito]) {
    t = Telefono(server, deposito: deposito);
    for (final m in mesiProvati) {
      t.guarda(m);
    }
    t.c.listen(ricordoProvider, (_, r) => controlla(r), fireImmediately: true);
  }

  Never sbaglio(String che) => fail('seme $seme, ${async.elapsed}: $che, dopo\n${storia.join('\n')}');

  void controlla(Ricordo r, {bool allaFine = false}) {
    if (!r.letto) return;
    for (final m in mesiProvati) {
      final letto = r.mesi[m];
      if (letto == null) continue;
      final vista = VistaMese.di(letto, coda: r.coda, note: r.note, oggi: DateTime(2027, 1, 16));
      final giusti = {
        for (final v in ammessi) v.values.where((s) => m.contiene(s.data)).fold(0, (n, s) => n + s.importo),
      };
      if (!giusti.contains(vista.totale)) sbaglio('$m: ${vista.totale} invece di $giusti');
      if (vista.spese.map((s) => s.id).toSet().length != vista.spese.length) sbaglio('doppioni in $m');
    }
    if (r.avvio == null || conRimborsi && !allaFine) return;
    final visto = effetti(r.coda, r.note).fold(r.avvio!, (a, o) => a.con(o));
    for (final p in ['p', 'q']) {
      final giusti = {for (final v in ammessi) v.values.where((s) => s.progetto == p).fold(0, (n, s) => n + s.importo)};
      final speso = visto.progetto(p)!.speso;
      if (!giusti.contains(speso)) sbaglio('speso di $p: $speso invece di $giusti');
    }
  }

  bool get entrato => t.c.read(sessioneProvider).value != null;

  void agisci(String che, Future<void> Function() fai, Voluto dopo) {
    storia.add('${async.elapsed} $che');
    ammessi = [voluto, dopo];
    aspetta(async, fai());
    ammessi = [dopo];
    controlla(t.c.read(ricordoProvider));
  }

  void passo() {
    final spese = voluto.values.where((s) => s.rimborsoDi == null).toList();
    switch (caso.nextInt(22)) {
      case < 5 when entrato:
        final nuova = _qualunque('s$numero');
        agisci('salva ${nuova.id} ${nuova.importo}', () => t.coda.salva(nuova), {...voluto, nuova.id: nuova});
      case < 9 when entrato && spese.isNotEmpty:
        final prima = spese[caso.nextInt(spese.length)], dopo = _qualunque(prima.id);
        agisci('corregge ${dopo.id} ${dopo.importo}', () => t.coda.salva(dopo, prima: caso.nextBool() ? prima : null), {
          for (final s in voluto.values)
            s.id: s.id == dopo.id
                ? dopo
                : s.rimborsoDi == dopo.id
                ? s.con(progetto: () => dopo.progetto)
                : s,
        });
      case < 11 when entrato && spese.isNotEmpty:
        final via = spese[caso.nextInt(spese.length)];
        tolte.add((via, voluto.values.where((s) => s.rimborsoDi == via.id).toList()));
        agisci('toglie ${via.id}', () => t.coda.togli(via), {
          for (final s in voluto.values)
            if (s.id != via.id && s.rimborsoDi != via.id) s.id: s,
        });
      case 11 when entrato && tolte.isNotEmpty:
        final (s, rimborsi) = tolte.removeLast();
        final sola = {...voluto, s.id: s}, conQuelli = {...sola, for (final r in rimborsi) r.id: r};
        storia.add('${async.elapsed} rimette ${s.id} ${s.importo}');
        ammessi = [voluto, sola, conQuelli];
        aspetta(async, t.coda.salva(s));
        // Se il server non sapeva ancora niente è lei, con i suoi rimborsi; se no è rinata con un altro id, da sola
        final rinata = [
          for (final o in t.scritte) ?o.dopo,
          for (final j in server.spese.values) Spesa.daJson(j),
        ].firstWhere((x) => x.descrizione == s.descrizione);
        ammessi = [
          rinata.id == s.id ? conQuelli : ({...sola, rinata.id: rinata}..remove(s.id)),
        ];
        controlla(t.c.read(ricordoProvider));
      case 12 when entrato && conRimborsi && spese.isNotEmpty:
        final origine = spese[caso.nextInt(spese.length)];
        final r = spesa(
          'r${numero++}',
          -1 - caso.nextInt(origine.importo),
          descrizione: 'rimborso $numero',
          data: DateTime(2026, 12, 1 + caso.nextInt(90)),
          progetto: caso.nextInt(4) == 0 ? null : origine.progetto,
          rimborsoDi: origine.id,
          modificata: 1000 + caso.nextInt(1000),
        );
        agisci('rimborso ${r.id} di ${origine.id} ${r.importo}', () => t.coda.salva(r), {
          ...voluto,
          r.id: r.con(progetto: () => origine.progetto),
        });
      case < 15:
        final d = Duration(milliseconds: caso.nextInt(20000));
        storia.add('${async.elapsed} passano $d');
        async.elapse(d);
      case < 17:
        final scelte = [null, null, ...Guasto.values];
        server.guasto = caso.nextInt(3) == 0 ? scelte[caso.nextInt(scelte.length)] : null;
        server.guastoScritture = caso.nextInt(3) == 0 ? scelte[caso.nextInt(scelte.length)] : null;
        server.prossimi
          ..clear()
          ..addAll([for (var i = caso.nextInt(4); i > 0; i--) scelte[caso.nextInt(scelte.length)]]);
        server.viaggio = Duration(milliseconds: [0, 0, 50, 700, 3000][caso.nextInt(5)]);
        t.deposito.lentezza = Duration(milliseconds: [0, 0, 5, 40][caso.nextInt(4)]);
        storia.add(
          '${async.elapsed} server: ${server.guasto} ${server.guastoScritture} ${server.prossimi} ${server.viaggio}',
        );
      case 17:
        storia.add('${async.elapsed} chiusa e riaperta');
        t.chiudi();
        tolte.clear();
        if (caso.nextBool()) async.elapse(Duration(seconds: caso.nextInt(30)));
        apri(t.deposito);
        async.flushMicrotasks();
      case 18:
        storia.add('${async.elapsed} torna sull\'app');
        t.risveglio.add(null);
      case 19:
        storia.add('${async.elapsed} aggiorna');
        t.c.read(aggiornaProvider)(mesiProvati[caso.nextInt(3)]);
      case 20 when caso.nextInt(4) == 0:
        storia.add('${async.elapsed} sessione chiusa dal server');
        server.token.clear();
      default:
        if (entrato) return;
        final (guasto, scritture) = (server.guasto, server.guastoScritture);
        server
          ..guasto = null
          ..guastoScritture = null
          ..prossimi.clear();
        storia.add('${async.elapsed} rientra');
        aspetta(async, t.c.read(sessioneProvider.notifier).entra(email, 'giusta'));
        server
          ..guasto = guasto
          ..guastoScritture = scritture;
    }
  }

  Spesa _qualunque(String id) => spesa(
    id,
    1 + caso.nextInt(9999),
    descrizione: 'versione ${numero++}',
    data: DateTime(2026, 12, 1 + caso.nextInt(90)),
    progetto: [null, 'p', 'q'][caso.nextInt(3)],
    modificata: 1000 + caso.nextInt(1000),
  );

  void allaFine() {
    storia.add('${async.elapsed} fine: il server torna sano');
    server
      ..guasto = null
      ..guastoScritture = null
      ..prossimi.clear()
      ..viaggio = const Duration(milliseconds: 20);
    t.risveglio.add(null);
    async.secondi(60); // se l'accesso è stato chiuso lo scopre adesso
    if (!entrato) aspetta(async, t.c.read(sessioneProvider.notifier).entra(email, 'giusta'));
    async.elapse(const Duration(minutes: 12));
    if (t.inCoda.isNotEmpty || t.scritte.isNotEmpty) {
      sbaglio('la coda non si è svuotata: ${[for (final o in t.inCoda) '${o.id} ${o.errore}']}');
    }
    List<String> righe(Iterable<Spesa> spese) =>
        [for (final s in spese) '${s.descrizione} ${s.importo} ${iso(s.data)} ${s.progetto}']..sort();
    final sulServer = righe(server.spese.values.map(Spesa.daJson)), volute = righe(voluto.values);
    if ('$sulServer' != '$volute') sbaglio('sul server\n  $sulServer\ninvece di\n  $volute');
    if (t.c.read(ricordoProvider).errori.isNotEmpty) sbaglio('errori rimasti');
    controlla(t.c.read(ricordoProvider), allaFine: true);
  }
}

/// Due schede sullo stesso telefono: ognuna scrive, corregge e toglie spese sue, mentre il server fa i capricci.
void dueSchede(int seme) => fakeAsync((async) {
  final caso = Random(seme), server = ServerFinto(async), a = Telefono(server)..guarda();
  final b = Telefono(server, deposito: a.deposito)..guarda();
  final volute = [<String, Spesa>{}, <String, Spesa>{}];
  async.subito();
  for (var i = 0; i < 60; i++) {
    final chi = caso.nextInt(2), t = [a, b][chi], sue = volute[chi];
    switch (caso.nextInt(8)) {
      case < 3:
        final s = spesa('$chi-$i', 1 + caso.nextInt(999));
        aspetta(async, t.coda.salva(s));
        sue[s.id] = s;
      case 3 when sue.isNotEmpty:
        final s = spesa(sue.keys.elementAt(caso.nextInt(sue.length)), 1 + caso.nextInt(999), modificata: 2000 + i);
        aspetta(async, t.coda.salva(s));
        sue[s.id] = s;
      case 4 when sue.isNotEmpty:
        aspetta(async, t.coda.togli(sue.remove(sue.keys.elementAt(caso.nextInt(sue.length)))!));
      case 5:
        async.elapse(Duration(milliseconds: caso.nextInt(15000)));
      case 6:
        t.risveglio.add(null);
      default:
        server.prossimi.addAll([
          for (var n = caso.nextInt(3); n > 0; n--) Guasto.values[caso.nextInt(Guasto.values.length)],
        ]);
        server.viaggio = Duration(milliseconds: [0, 100, 2000][caso.nextInt(3)]);
    }
  }
  server.prossimi.clear();
  a.risveglio.add(null);
  b.risveglio.add(null);
  async.elapse(const Duration(minutes: 12));
  final sulServer = {for (final s in server.spese.values) s['id']: s['importo']};
  expect(sulServer, {for (final v in volute) ...v.map((k, s) => MapEntry(k, s.importo))}, reason: 'seme $seme');
  expect([a.scritte, a.inCoda], everyElement(isEmpty), reason: 'seme $seme');
  final totale = sulServer.values.fold(0, (n, x) => n + (x as int));
  a.risveglio.add(null);
  b.risveglio.add(null);
  async.secondi(20);
  for (final t in [a, b]) {
    expect(t.inCoda, isEmpty);
    expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, totale, reason: 'seme $seme');
  }
  a.chiudi();
  b.chiudi();
}, initialTime: inizio);

/// Quante storie provare. Di più, ogni tanto: `flutter test --dart-define=STORIE=4000 test/stato/caso_test.dart`
const storie = int.fromEnvironment('STORIE', defaultValue: 80);

void main() {
  const alla = 40;
  for (var primo = 0; primo < storie; primo += alla) {
    test('niente si perde e niente si conta due volte, semi da $primo', () {
      for (var seme = primo; seme < primo + alla; seme++) {
        fakeAsync((async) {
          final p = Prova(async, ServerFinto(async), seme);
          for (var i = 0; i < 45; i++) {
            p.passo();
          }
          p.allaFine();
          p.t.chiudi();
        }, initialTime: inizio);
      }
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  for (var primo = 0; primo < storie; primo += alla) {
    test('due schede aperte non si perdono niente, semi da $primo', () {
      for (var seme = primo; seme < primo + alla; seme++) {
        dueSchede(seme);
      }
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
