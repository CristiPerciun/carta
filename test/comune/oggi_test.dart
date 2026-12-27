import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quaderno_app/comune/eventi.dart';
import 'package:quaderno_app/comune/giorno.dart';
import 'package:quaderno_app/comune/oggi.dart';

void main() {
  void conOrologio(
    DateTime inizio,
    void Function(
      FakeAsync async,
      ProviderContainer c,
      StreamController<void> risveglio,
      void Function(DateTime) sposta,
    )
    corpo,
  ) => fakeAsync((async) {
    final orologio = async.getClock(inizio);
    var salto = Duration.zero;
    final risveglio = StreamController<void>.broadcast();
    final c = ProviderContainer(
      overrides: [
        oraProvider.overrideWithValue(() => orologio.now().add(salto)),
        risveglioProvider.overrideWithValue(risveglio.stream),
      ],
    );
    corpo(async, c, risveglio, (a) => salto = a.difference(orologio.now()));
    c.dispose();
    expect(async.pendingTimers, isEmpty);
  });

  test('cambia da solo a mezzanotte, ogni notte', () {
    conOrologio(DateTime(2027, 1, 16, 23, 59, 30), (async, c, _, _) {
      final visti = <String>[];
      c.listen(oggiProvider, (_, d) => visti.add(iso(d)), fireImmediately: true);
      async.elapse(const Duration(seconds: 29));
      expect(visti, ['2027-01-16']);
      async.elapse(const Duration(seconds: 2));
      expect(visti, ['2027-01-16', '2027-01-17']);
      async.elapse(const Duration(days: 2));
      expect(visti.last, '2027-01-19');
      expect(visti.length, 4, reason: 'una volta per notte');
    });
  });

  test('anche la notte in cui cambia l\'ora', () {
    conOrologio(DateTime(2027, 3, 27, 23), (async, c, _, _) {
      c.listen(oggiProvider, (_, _) {});
      async.elapse(const Duration(hours: 1, seconds: 1));
      expect(iso(c.read(oggiProvider)), '2027-03-28');
      async.elapse(const Duration(hours: 25));
      expect(iso(c.read(oggiProvider)), '2027-03-29');
    });
  });

  test('tornando sull\'app si accorge che il giorno è passato mentre il telefono dormiva', () {
    conOrologio(DateTime(2027, 1, 16, 10), (async, c, risveglio, sposta) {
      c.listen(oggiProvider, (_, _) {});
      sposta(DateTime(2027, 1, 18, 8)); // i timer di un'app in sottofondo non scattano
      expect(iso(c.read(oggiProvider)), '2027-01-16');
      risveglio.add(null);
      async.elapse(const Duration(milliseconds: 1));
      expect(iso(c.read(oggiProvider)), '2027-01-18');
    });
  });
}
