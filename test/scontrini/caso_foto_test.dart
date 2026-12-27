// Scontrini fotografati a caso, mentre il server va e viene, perde le risposte, si rompe, rifiuta, chiude la sessione, il
// telefono si riempie e l'app viene chiusa a metà di qualunque cosa. A ogni passo ogni scontrino voluto è intero da qualche
// parte, sul telefono o sul server; alla fine sono tutti sul server, una volta sola, con i pezzi giusti al loro posto. In
// mezzo si scrivono anche delle spese: le due code non si devono disturbare.
import 'dart:math';

import 'package:carta/scontrini/coda_foto.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'foto_attrezzi.dart';

class Storia {
  Storia(this.async, this.seme) : caso = Random(seme), server = ServerFinto(async) {
    server
      ..mettiProgetto('p', 'Bagno')
      ..ammessi = {email};
    s = conScontrini(server);
    apri();
  }

  final FakeAsync async;
  final int seme;
  final Random caso;
  final ServerFinto server;
  late final ServerScontrini s;
  late Telefono t;
  var numero = 0;

  /// Gli scontrini che devono arrivare, con i loro pezzi, e quelli buttati via.
  final voluti = <String, List<String>>{}, buttati = <String>{};
  final spese = <String, int>{};

  /// Quello che si sta salvando: può arrivare al server prima che qui si sappia che è salvo.
  String? inCorso;
  final storia = <String>[];

  void apri([DepositoCapriccioso? deposito]) {
    t = Telefono(server, deposito: deposito)..guardaTutto();
    t.c.listen(codaFotoProvider, (_, _) => controlla());
  }

  Never sbaglio(String che) => fail('seme $seme, ${async.elapsed}: $che, dopo\n${storia.join('\n')}');

  bool get entrato => t.c.read(sessioneProvider).value != null;

  Map<int, String> sulServer(String id) => {
    for (final MapEntry(:key, :value) in (s.pezzi[id] ?? const {}).entries) key: contenuto(value),
  };

  /// Nessuno manca, in nessun momento, nemmeno per un attimo.
  void controlla() {
    final chiavi = ChiaviFoto(email), voci = t.deposito.voci;
    for (final MapEntry(key: id, value: pezzi) in voluti.entries) {
      final quiTutto =
          voci.containsKey(chiavi.testa(id)) &&
          [for (var n = 1; n <= pezzi.length; n++) chiavi.pezzo(id, n)].every(voci.containsKey);
      if (!quiTutto && sulServer(id).length != pezzi.length) sbaglio('$id non è intero da nessuna parte');
    }
    for (final id in s.pezzi.keys) {
      final giusti = voluti[id];
      if (giusti == null && !buttati.contains(id) && id != inCorso) sbaglio('$id non l\'ha voluto nessuno');
      sulServer(id).forEach((n, c) {
        if (giusti != null && giusti[n - 1] != c) sbaglio('$id, pezzo $n: $c');
      });
    }
  }

  void passo() {
    final inCoda = t.fotoInCoda.where((f) => !f.tolto).toList();
    switch (caso.nextInt(24)) {
      case < 6 when entrato:
        final id = 'f${numero++}', pezzi = [for (var n = 0; n <= caso.nextInt(4); n++) '$id.$n'];
        storia.add('${async.elapsed} scatta $id, ${pezzi.length} pezzi');
        inCorso = id;
        try {
          aspetta(
            async,
            t.codaFoto.aggiungi(id, [for (final p in pezzi) foto(p)], progetto: caso.nextBool() ? 'p' : null),
          );
          voluti[id] = pezzi;
        } on ErroreDeposito {
          storia.add('  il telefono è pieno');
        }
        inCorso = null;
      case < 9 when entrato:
        final nuova = spesa('s${numero++}', 1 + caso.nextInt(999));
        storia.add('${async.elapsed} scrive ${nuova.id}');
        try {
          aspetta(async, t.coda.salva(nuova));
          spese[nuova.id] = nuova.importo;
        } on ErroreDeposito {
          storia.add('  il telefono è pieno');
        }
      case < 11 when entrato && inCoda.isNotEmpty:
        final id = inCoda[caso.nextInt(inCoda.length)].id;
        storia.add('${async.elapsed} butta $id');
        // Da quando lo si è detto non serve più a nessuno, comunque vada
        final pezzi = voluti.remove(id)!;
        buttati.add(id);
        try {
          aspetta(async, t.codaFoto.scarta(id));
        } on ErroreRete catch (e) {
          storia.add('  non buttato: $e');
          voluti[id] = pezzi;
          buttati.remove(id);
        }
      case 11 when entrato && inCoda.any((f) => f.errore != null):
        final id = inCoda.firstWhere((f) => f.errore != null).id;
        storia.add('${async.elapsed} riprova $id');
        try {
          aspetta(async, t.codaFoto.riprova(id));
        } on ErroreDeposito {
          storia.add('  il telefono è pieno');
        }
      case < 15:
        final d = Duration(milliseconds: caso.nextInt(20000));
        storia.add('${async.elapsed} passano $d');
        async.elapse(d);
      case < 18:
        final scelte = [null, null, ...Guasto.values];
        server.guasto = caso.nextInt(3) == 0 ? scelte[caso.nextInt(scelte.length)] : null;
        server.guastoScritture = caso.nextInt(3) == 0 ? scelte[caso.nextInt(scelte.length)] : null;
        server.prossimi
          ..clear()
          ..addAll([for (var i = caso.nextInt(6); i > 0; i--) scelte[caso.nextInt(scelte.length)]]);
        server.viaggio = Duration(milliseconds: [0, 0, 50, 700, 3000][caso.nextInt(5)]);
        t.deposito
          ..lentezza = Duration(milliseconds: [0, 0, 5, 40][caso.nextInt(4)])
          ..pieno = caso.nextInt(8) == 0;
        s.rifiuta.clear();
        if (caso.nextInt(3) == 0) {
          for (final f in inCoda) {
            if (caso.nextBool()) s.rifiuta[caso.nextBool() ? f.id : '${f.id}/1'] = 'Così no';
          }
        }
        storia.add(
          '${async.elapsed} server: ${server.guasto} ${server.guastoScritture} ${server.prossimi} ${server.viaggio}, '
          'rifiuta ${s.rifiuta.keys}, telefono pieno ${t.deposito.pieno}',
        );
      case 18 || 19:
        storia.add('${async.elapsed} chiusa e riaperta');
        t.chiudi();
        if (caso.nextBool()) async.elapse(Duration(seconds: caso.nextInt(30)));
        apri(t.deposito);
        async.flushMicrotasks();
      case 20:
        storia.add('${async.elapsed} torna sull\'app');
        t.risveglio.add(null);
      case 21 when caso.nextInt(3) == 0:
        storia.add('${async.elapsed} sessione chiusa dal server');
        server.token.clear();
      case 22 when entrato && caso.nextInt(3) == 0 && !t.deposito.pieno:
        storia.add('${async.elapsed} esce');
        aspetta(async, t.c.read(sessioneProvider.notifier).esci());
      default:
        if (!entrato) rientra();
    }
    async.flushMicrotasks();
    controlla();
  }

  void rientra() {
    final (guasto, scritture, pieno) = (server.guasto, server.guastoScritture, t.deposito.pieno);
    server
      ..guasto = null
      ..guastoScritture = null
      ..prossimi.clear();
    t.deposito.pieno = false;
    storia.add('${async.elapsed} rientra');
    aspetta(async, t.c.read(sessioneProvider.notifier).entra(email, 'giusta'));
    server
      ..guasto = guasto
      ..guastoScritture = scritture;
    t.deposito.pieno = pieno;
  }

  void allaFine() {
    storia.add('${async.elapsed} fine: torna tutto sano');
    server
      ..guasto = null
      ..guastoScritture = null
      ..prossimi.clear()
      ..viaggio = const Duration(milliseconds: 20);
    s.rifiuta.clear();
    t.deposito.pieno = false;
    t.risveglio.add(null);
    async.elapse(const Duration(minutes: 3));
    if (!entrato) rientra();
    async.elapse(const Duration(minutes: 12));
    for (final f in t.fotoInCoda.where((f) => f.errore != null).toList()) {
      if (f.errore != 'Così no') sbaglio('${f.id} rifiutato: ${f.errore}');
      aspetta(async, t.codaFoto.riprova(f.id));
    }
    async.elapse(const Duration(minutes: 12));
    if (t.fotoInCoda.isNotEmpty) sbaglio('la coda non si è svuotata: ${[for (final f in t.fotoInCoda) f.toJson()]}');
    if (t.chiaviDelleFoto.isNotEmpty) sbaglio('sul telefono è rimasto ${t.chiaviDelleFoto}');
    controlla();
    for (final MapEntry(key: id, value: pezzi) in voluti.entries) {
      if (s.scontrini[id]!['stato'] == 'scartato') sbaglio('$id scartato');
      if (sulServer(id).length != pezzi.length) sbaglio('$id: ${sulServer(id)}');
    }
    for (final id in buttati) {
      if (s.scontrini[id] case final x? when x['stato'] != 'scartato') sbaglio('$id è tornato');
    }
    final scritte = {for (final x in server.spese.values) x['id']: x['importo']};
    if (!mapEquals(scritte, spese)) sbaglio('spese $scritte invece di $spese');
  }
}

/// Due schede sullo stesso telefono: ognuna scatta le sue, e tutte e due provano a mandarle.
void dueSchede(int seme) => fakeAsync((async) {
  final caso = Random(seme), server = ServerFinto(async), s = conScontrini(server);
  final a = Telefono(server)..guardaTutto(), b = Telefono(server, deposito: a.deposito)..guardaTutto();
  final voluti = <String, int>{}, buttati = <String>{};
  async.subito();
  for (var i = 0; i < 40; i++) {
    final t = [a, b][caso.nextInt(2)];
    // quelle che l'altra scheda ha già buttato qui possono vedersi ancora per un po'
    final inCoda = t.fotoInCoda.where((f) => !f.tolto && voluti.containsKey(f.id)).toList();
    switch (caso.nextInt(8)) {
      case < 3:
        final pezzi = 1 + caso.nextInt(4);
        aspetta(async, t.codaFoto.aggiungi('f$i', [for (var n = 1; n <= pezzi; n++) foto('f$i.$n')]));
        voluti['f$i'] = pezzi;
      case 3 when inCoda.isNotEmpty:
        final id = inCoda[caso.nextInt(inCoda.length)].id, pezzi = voluti.remove(id)!;
        buttati.add(id);
        try {
          aspetta(async, t.codaFoto.scarta(id));
        } on ErroreRete {
          voluti[id] = pezzi; // l'altra scheda l'aveva appena consegnato
          buttati.remove(id);
        }
      case 4:
        async.elapse(Duration(milliseconds: caso.nextInt(15000)));
      case 5:
        t.risveglio.add(null);
      default:
        server.prossimi.addAll([
          for (var n = caso.nextInt(4); n > 0; n--) Guasto.values[caso.nextInt(Guasto.values.length)],
        ]);
        server.viaggio = Duration(milliseconds: [0, 100, 2000][caso.nextInt(3)]);
    }
  }
  server.prossimi.clear();
  a.risveglio.add(null);
  b.risveglio.add(null);
  async.elapse(const Duration(minutes: 12));
  for (final MapEntry(key: id, value: pezzi) in voluti.entries) {
    expect(
      [for (final MapEntry(:key, :value) in (s.pezzi[id] ?? const {}).entries) '$key ${contenuto(value)}']..sort(),
      [for (var n = 1; n <= pezzi; n++) '$n $id.$n'],
      reason: 'seme $seme',
    );
  }
  expect(s.scontrini.keys.toSet().difference({...voluti.keys, ...buttati}), isEmpty, reason: 'seme $seme');
  for (final id in buttati) {
    expect(s.scontrini[id]?['stato'], anyOf(isNull, 'scartato'), reason: 'seme $seme, $id');
  }
  expect([a.fotoInCoda, b.fotoInCoda, a.chiaviDelleFoto], everyElement(isEmpty), reason: 'seme $seme');
  a.chiudi();
  b.chiudi();
}, initialTime: inizio);

/// Quante storie provare. Di più, ogni tanto: `flutter test --dart-define=STORIE=4000 test/scontrini/caso_foto_test.dart`
const storie = int.fromEnvironment('STORIE', defaultValue: 80);

void main() {
  const alla = 40;
  for (var primo = 0; primo < storie; primo += alla) {
    test('C7: nessuna foto si perde e nessuna arriva due volte, semi da $primo', () {
      for (var seme = primo; seme < primo + alla; seme++) {
        fakeAsync((async) {
          final p = Storia(async, seme);
          for (var i = 0; i < 45; i++) {
            p.passo();
          }
          p.allaFine();
          p.t.chiudi();
        }, initialTime: inizio);
      }
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('C7: due schede aperte non se ne perdono nessuna, semi da $primo', () {
      for (var seme = primo; seme < primo + alla; seme++) {
        dueSchede(seme);
      }
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
