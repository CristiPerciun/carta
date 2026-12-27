// Nel browser vero: flutter test --platform chrome. Su Windows, con Flutter 3.47, parte solo da una copia del progetto
// con questo file e deposito_prove.dart direttamente in test/, e con accanto la cartella canvaskit di flutter_web_sdk.
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:carta/comune/deposito.dart';
import 'package:carta/comune/deposito_web.dart';
import 'package:carta/comune/eventi.dart';
import 'package:carta/comune/eventi_web.dart' show risvegli;
import 'package:web/web.dart' as web;

import 'deposito_prove.dart';

@JS('cartaOccupata')
external bool? get occupato;

/// Apre il deposito da fuori, come farebbe un'altra scheda.
Future<web.IDBDatabase> daFuori(String nome, [int? versione]) {
  final esito = Completer<web.IDBDatabase>();
  final r = versione == null ? web.window.indexedDB.open(nome) : web.window.indexedDB.open(nome, versione);
  r.onsuccess = ((web.Event _) => esito.complete(r.result! as web.IDBDatabase)).toJS;
  r.onerror = ((web.Event _) => esito.completeError('non si apre')).toJS;
  return esito.future;
}

void main() {
  group('IndexedDB', () => proveDeposito(() => DepositoWeb(nome: 'prove')));

  test('quando finisce di scrivere lo vede anche chi apre da un\'altra parte', () async {
    await DepositoWeb(nome: 'altrove').scrivi({'k': 'v'});
    final db = await daFuori('altrove');
    final r = db.transaction('voci'.toJS, 'readonly').objectStore('voci').get('k'.toJS);
    final letto = Completer<String?>();
    r.onsuccess = ((web.Event _) => letto.complete((r.result as JSString?)?.toDart)).toJS;
    expect(await letto.future, 'v');
    db.close();
  });

  test('se il collegamento cade, come fa iOS con le app in sottofondo, lo riapre e non perde niente', () async {
    final d = DepositoWeb(nome: 'caduto');
    await d.scrivi({'a': '1'});
    (await d.collegamento).close();
    await d.scrivi({'b': '2'});
    (await d.collegamento).close();
    expect(await d.leggi(''), {'a': '1', 'b': '2'});
  });

  test('lascia aggiornare il deposito a una versione più nuova dell\'app, e allora lo dice', () async {
    final vecchio = DepositoWeb(nome: 'nuovo');
    await vecchio.scrivi({'a': '1'});
    final db = await daFuori('nuovo', 2).timeout(const Duration(seconds: 3));
    expect(db.version, 2);
    db.close();
    await expectLater(vecchio.scrivi({'b': '2'}), throwsA(isA<ErroreDeposito>()));
  });

  test('una scrittura che non finisce si annulla: non può comparire dopo aver detto che non è salvata', () async {
    final d = DepositoWeb(nome: 'bloccato');
    await d.scrivi({'a': '1'});
    final db = await daFuori('bloccato');
    final altra = db.transaction('voci'.toJS, 'readwrite').objectStore('voci');
    var ancora = true;
    void tieni() {
      if (ancora) altra.get('a'.toJS).onsuccess = ((web.Event _) => tieni()).toJS;
    }

    tieni(); // un'altra scheda tiene occupato il deposito
    await expectLater(d.scrivi({'b': '2'}), throwsA(isA<ErroreDeposito>()));
    ancora = false;
    expect(await d.leggi(''), {'a': '1'});
    db.close();
  });

  test('la rete che torna e la pagina che ricompare danno un segnale', () async {
    var segnali = 0;
    final ascolto = risvegli().listen((_) => segnali++);
    web.window.dispatchEvent(web.Event('online'));
    web.document.dispatchEvent(web.Event('visibilitychange')); // qui la pagina è visibile
    web.window.dispatchEvent(web.Event('offline'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(segnali, 2);
    await ascolto.cancel();
  });

  test('segnaOccupato lo dice alla pagina, finché non ha finito anche l\'ultimo', () {
    segnaOccupato('spesa', true);
    segnaOccupato('importi', true);
    expect(occupato, isTrue);
    segnaOccupato('spesa', false);
    expect(occupato, isTrue);
    segnaOccupato('importi', false);
    expect(occupato, isFalse);
  });
}
