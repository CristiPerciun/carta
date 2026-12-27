import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'password_salvata.dart';

Cassaforte apriCassaforte() => CassaforteWeb();

extension type _Chiave._(JSObject _) implements JSObject {
  external factory _Chiave({String name, int length});
}

extension type _Cifrare._(JSObject _) implements JSObject {
  external factory _Cifrare({String name, JSUint8Array iv});
}

/// AES-GCM a 256 bit, con le funzioni del browser. La chiave nasce «non esportabile» e sta in un deposito suo: il browser la
/// usa per noi, ma non la dà a nessuno. Su iPhone la protegge il portachiavi del telefono.
class CassaforteWeb implements Cassaforte {
  CassaforteWeb({this.nome = 'carta-chiave'});

  final String nome;

  static const _scaffale = 'chiavi', _voce = 'password';

  web.SubtleCrypto get _cifra => web.window.crypto.subtle;

  @override
  Future<String> chiudi(String testo) async {
    final chiave = await _chiave() ?? await _nuova();
    // Un numero nuovo ogni volta: la stessa password chiusa due volte dà due testi diversi
    final iv = web.window.crypto.getRandomValues(Uint8List(12).toJS) as JSUint8Array;
    final chiuso = await _cifra.encrypt(_come(iv), chiave, utf8.encode(testo).toJS).toDart as JSArrayBuffer;
    return '${base64Encode(iv.toDart)}.${base64Encode(chiuso.toDart.asUint8List())}';
  }

  @override
  Future<String?> apri(String chiuso) async {
    final chiave = await _chiave();
    if (chiave == null) return null;
    try {
      final [iv, dati] = [for (final p in chiuso.split('.')) base64Decode(p).toJS];
      final testo = await _cifra.decrypt(_come(iv), chiave, dati).toDart as JSArrayBuffer;
      return utf8.decode(testo.toDart.asUint8List());
    } catch (_) {
      return null; // chiuso con un'altra chiave, o rovinato
    }
  }

  static _Cifrare _come(JSUint8Array iv) => _Cifrare(name: 'AES-GCM', iv: iv);

  Future<web.CryptoKey> _nuova() async {
    final come = _Chiave(name: 'AES-GCM', length: 256), usi = ['encrypt'.toJS, 'decrypt'.toJS].toJS;
    final nuova = await _cifra.generateKey(come, false, usi).toDart as web.CryptoKey;
    await _con('readwrite', (scaffale) => scaffale.put(nuova, _voce.toJS));
    return nuova;
  }

  Future<web.CryptoKey?> _chiave() async =>
      await _con('readonly', (scaffale) => scaffale.get(_voce.toJS)) as web.CryptoKey?;

  Future<JSAny?> _con(String modo, web.IDBRequest Function(web.IDBObjectStore scaffale) fai) async {
    final richiesta = web.window.indexedDB.open(nome, 1);
    richiesta.onupgradeneeded = ((web.Event _) {
      (richiesta.result! as web.IDBDatabase).createObjectStore(_scaffale);
    }).toJS;
    final db = await _esito(richiesta) as web.IDBDatabase;
    try {
      return await _esito(fai(db.transaction(_scaffale.toJS, modo).objectStore(_scaffale)));
    } finally {
      db.close();
    }
  }

  static Future<JSAny?> _esito(web.IDBRequest richiesta) {
    final esito = Completer<JSAny?>();
    richiesta.onsuccess = ((web.Event _) => esito.complete(richiesta.result)).toJS;
    richiesta.onerror = ((web.Event _) {
      esito.completeError(StateError('La chiave non si legge: ${richiesta.error?.message}'));
    }).toJS;
    return esito.future;
  }
}
