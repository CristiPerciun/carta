import 'package:flutter_test/flutter_test.dart';
import 'package:quaderno_app/comune/deposito.dart';

/// Quello che ogni deposito deve fare: in memoria (deposito_test.dart) e nel browser (deposito_web_test.dart). [apri]
/// apre sempre lo stesso, come due schede o come chi chiude l'app e la riapre.
void proveDeposito(Deposito Function() apri) {
  test('scrive, rilegge e toglie', () async {
    final d = apri();
    await d.scrivi({'a/uno': '1', 'a/due': 'è già 🍕', 'b/uno': '3'});
    expect(await d.leggi('a/'), {'a/uno': '1', 'a/due': 'è già 🍕'});
    await d.scrivi({'a/uno': null, 'a/tre': '4', 'a/mai vista': null});
    expect(await d.leggi('a/'), {'a/due': 'è già 🍕', 'a/tre': '4'});
    expect(await d.leggi(''), hasLength(3));
    expect(await d.leggi('z/'), isEmpty);
  });

  test('il prefisso è l\'inizio della chiave, e nient\'altro', () async {
    final d = apri();
    await d.scrivi({'p/coda/1': 'sì', 'p/coda': 'no', 'p/coda2/1': 'no', 'P/coda/1': 'no', 'p/coda/\u{1F355}': 'sì'});
    expect((await d.leggi('p/coda/')).values.toSet(), {'sì'});
    expect(await d.leggi('p/coda/'), hasLength(2));
  });

  test('chi riapre ritrova tutto', () async {
    await apri().scrivi({'c/uno': 'x' * 100000});
    expect((await apri().leggi('c/'))['c/uno'], hasLength(100000));
  });

  test('cambia passa quello che c\'è, e scrive anche altre chiavi', () async {
    final d = apri();
    await d.scrivi({'d/uno': '1'});
    var viste = const <String, String>{};
    await d.cambia(['d/uno', 'd/due'], (voci) {
      viste = {...voci};
      return {'d/uno': null, 'd/due': '${voci['d/uno']}2', 'd/tre': '3'};
    });
    expect(viste, {'d/uno': '1'});
    expect(await d.leggi('d/'), {'d/due': '12', 'd/tre': '3'});
    await d.cambia(['d/due'], (_) => const {});
    expect(await d.leggi('d/'), hasLength(2));
  });

  test('due schede che cambiano la stessa voce non si coprono', () async {
    final a = apri(), b = apri();
    await a.scrivi({'e/conta': '0'});
    Future<void> uno(Deposito d) => d.cambia(['e/conta'], (v) => {'e/conta': '${int.parse(v['e/conta']!) + 1}'});
    await Future.wait([
      for (var i = 0; i < 25; i++) ...[uno(a), uno(b)],
    ]);
    expect(await a.leggi('e/'), {'e/conta': '50'});
  });

  test('se chi chiama si sbaglia non resta scritto niente, e l\'errore è il suo', () async {
    final d = apri();
    await d.scrivi({'f/uno': '1'});
    await expectLater(d.cambia(['f/uno'], (_) => throw StateError('sbagliato')), throwsStateError);
    expect(await d.leggi('f/'), {'f/uno': '1'});
    await d.scrivi({'f/due': '2'}); // e dopo funziona ancora
    expect(await d.leggi('f/'), hasLength(2));
  });

  test('chiedere di proteggere i dati non dà mai errore', () => apri().proteggi());
}
