import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'deposito.dart';

Deposito apriDeposito() => DepositoWeb();

/// IndexedDB, con un solo scaffale di testi.
class DepositoWeb implements Deposito {
  DepositoWeb({this.nome = 'quaderno'});

  final String nome;

  static const _scaffale = 'voci';

  /// Un collegamento morto può non rispondere mai: dopo tanto così lo si considera perduto.
  static const _attesa = Duration(seconds: 5);

  Future<web.IDBDatabase>? _collegamento;

  @visibleForTesting
  Future<web.IDBDatabase> get collegamento => _collegamento ??= _apri();

  @override
  Future<Map<String, String>> leggi(String prefisso) => _con((db) async {
    final lettura = db.transaction(_scaffale.toJS, 'readonly');
    final voci = lettura.objectStore(_scaffale);
    // Tutte le chiavi che cominciano così: \uffff viene dopo ogni altro carattere
    final intervallo = web.IDBKeyRange.bound(prefisso.toJS, '$prefisso\uffff'.toJS);
    final chiavi = voci.getAllKeys(intervallo), valori = voci.getAll(intervallo);
    await _finita(lettura);
    return Map.fromIterables(_testi(chiavi), _testi(valori));
  });

  @override
  Future<void> cambia(Iterable<String> chiavi, Map<String, String?> Function(Map<String, String> voci) come) =>
      _con((db) async {
        final scrittura = db.transaction(
          _scaffale.toJS,
          'readwrite',
          // «strict»: finisce quando i dati sono sul disco, non quando il sistema promette di metterceli
          web.IDBTransactionOptions(durability: 'strict'),
        );
        final voci = scrittura.objectStore(_scaffale);
        final lette = {for (final k in chiavi) k: voci.get(k.toJS)};
        (Object, StackTrace)? sbaglio;

        void scrivi() {
          try {
            final nuove = come({for (final MapEntry(:key, :value) in lette.entries) key: ?_testo(value.result)});
            for (final MapEntry(:key, :value) in nuove.entries) {
              value == null ? voci.delete(key.toJS) : voci.put(value.toJS, key.toJS);
            }
          } catch (e, traccia) {
            // un errore di chi chiama non deve lasciare scritta una parte
            sbaglio = (e, traccia);
            scrittura.abort();
          }
        }

        if (lette.isEmpty) {
          scrivi();
        } else {
          // le risposte arrivano nell'ordine delle domande: con l'ultima ci sono tutte
          lette.values.last.onsuccess = ((web.Event _) => scrivi()).toJS;
        }
        try {
          await _finita(scrittura);
        } catch (_) {
          if (sbaglio case (final e, final traccia)) Error.throwWithStackTrace(_DiChiChiama(e), traccia);
          rethrow;
        }
      });

  @override
  Future<void> proteggi() async {
    try {
      await web.window.navigator.storage.persist().toDart;
    } catch (_) {
      // è solo una richiesta: se il browser non la conosce o dice di no si va avanti lo stesso
    }
  }

  /// iOS chiude il collegamento di un'app rimasta in sottofondo, e se ne accorge solo chi prova a usarlo: allora si
  /// riapre e si riprova, una volta. Rifare una scrittura è sicuro: riparte da quello che c'è scritto.
  Future<T> _con<T>(Future<T> Function(web.IDBDatabase db) fai) async {
    for (var ancora = true; ; ancora = false) {
      final aperto = collegamento;
      try {
        return await fai(await aperto);
      } on _DiChiChiama catch (e, traccia) {
        Error.throwWithStackTrace(e.errore, traccia);
      } catch (_) {
        if (identical(_collegamento, aperto)) _collegamento = null;
        aperto.then((db) => db.close()).ignore();
        if (!ancora) throw const ErroreDeposito();
      }
    }
  }

  Future<web.IDBDatabase> _apri() async {
    final esito = Completer<web.IDBDatabase>();
    final richiesta = web.window.indexedDB.open(nome, 1);
    richiesta.onupgradeneeded = ((web.Event _) => _db(richiesta).createObjectStore(_scaffale)).toJS;
    richiesta.onerror = ((web.Event _) => esito.completeError(const ErroreDeposito())).toJS;
    richiesta.onsuccess = ((web.Event _) {
      final db = _db(richiesta);
      // Un'altra scheda, con una versione più nuova dell'app, deve poter aggiornare il deposito
      db.onversionchange = ((web.Event _) => db.close()).toJS;
      esito.complete(db);
    }).toJS;
    return esito.future.timeout(_attesa);
  }

  static web.IDBDatabase _db(web.IDBRequest richiesta) => richiesta.result! as web.IDBDatabase;

  /// Finisce quando la transazione è scritta davvero, non quando le sue richieste sono andate.
  static Future<void> _finita(web.IDBTransaction t) async {
    final esito = Completer<void>();
    t.oncomplete = ((web.Event _) => esito.complete()).toJS;
    t.onabort = ((web.Event _) => esito.completeError(const ErroreDeposito())).toJS;
    try {
      await esito.future.timeout(_attesa);
    } on TimeoutException {
      // Annullata, e non lasciata lì: potrebbe scrivere più tardi una spesa che si è detta non salvata
      t.abort();
      rethrow;
    }
  }

  static List<String> _testi(web.IDBRequest richiesta) => [
    for (final v in (richiesta.result! as JSArray<JSAny?>).toDart) _testo(v)!,
  ];

  static String? _testo(JSAny? v) => (v as JSString?)?.toDart;
}

/// Un errore della funzione passata a [DepositoWeb.cambia]: non è colpa del deposito, e riprovare non serve.
class _DiChiChiama implements Exception {
  const _DiChiChiama(this.errore);

  final Object errore;
}
