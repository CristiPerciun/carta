import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/deposito.dart';
import '../comune/rete.dart';

@immutable
class Sessione {
  const Sessione({required this.email, required this.nome, required this.token});

  factory Sessione.daJson(Map<String, dynamic> j) =>
      Sessione(email: j['email'] as String, nome: j['nome'] as String, token: j['token'] as String);

  final String email, nome, token;

  Map<String, dynamic> toJson() => {'email': email, 'nome': nome, 'token': token};
}

/// Chi è entrato, o null. Si ricorda sul telefono finché non si esce o il server la chiude.
class SessioneNotifier extends AsyncNotifier<Sessione?> {
  @override
  Future<Sessione?> build() async {
    try {
      return _scritta(await ref.watch(depositoProvider).leggi(Chiavi.sessione));
    } catch (_) {
      return null; // il deposito non si apre, o la voce è rovinata: si entra di nuovo
    }
  }

  static Sessione? _scritta(Map<String, String> voci) {
    final voce = voci[Chiavi.sessione];
    return voce == null ? null : Sessione.daJson(jsonDecode(voce) as Map<String, dynamic>);
  }

  /// Con l'email e la password di Casa. Lancia ErroreRete con la frase da mostrare.
  Future<void> entra(String email, String password) async {
    await future;
    final rete = ref.read(reteProvider);
    final j = await rete.chiama('POST', '/casa/api/login', corpo: {'email': email.trim(), 'password': password});
    final sessione = Rete.capisci(
      () => Sessione(
        email: (j['email'] as String).toLowerCase(),
        nome: j['name'] as String? ?? '',
        token: j['token'] as String,
      ),
    );
    try {
      // Che qui l'account non abbia un profilo si scopre adesso, e non alla prima spesa
      await rete.chiama('GET', '/carta/api/avvio', token: sessione.token);
    } on ErroreRete {
      _lasciaCasa(sessione.token); // un accesso che non serve a nessuno non resta aperto
      rethrow;
    }
    try {
      await ref.read(depositoProvider).scrivi({Chiavi.sessione: jsonEncode(sessione)});
    } on ErroreDeposito {
      // entra lo stesso: dovrà rifarlo la prossima volta che apre l'app
    }
    state = AsyncData(sessione);
  }

  /// Le spese non ancora partite restano sul telefono e ripartono quando rientra lo stesso account.
  Future<void> esci() async {
    final sessione = state.value;
    if (sessione == null) return;
    state = const AsyncData(null);
    _lasciaCasa(sessione.token);
    final deposito = ref.read(depositoProvider), chiavi = Chiavi(sessione.email);
    try {
      final voci = await deposito.leggi(chiavi.tutte);
      await deposito.scrivi({
        Chiavi.sessione: null,
        for (final k in voci.keys)
          if (!k.startsWith(chiavi.coda)) k: null,
      });
    } on ErroreDeposito {
      // se l'accesso è rimasto scritto non apre più niente: il server l'ha chiuso
    }
  }

  /// Il server non riconosce più [token]: si torna all'accesso. La coda e i dati visti restano dove sono.
  Future<void> scaduta(String token) async {
    if (!ref.mounted || state.value?.token != token) return; // la risposta tardiva di un accesso già finito
    state = const AsyncData(null);
    try {
      await ref.read(depositoProvider).cambia([Chiavi.sessione], (voci) {
        // un'altra scheda può essere già rientrata: il suo accesso non si tocca
        return _scritta(voci)?.token == token ? {Chiavi.sessione: null} : const {};
      });
    } on ErroreDeposito {
      // alla prossima apertura il server lo rifiuterà di nuovo
    }
  }

  void _lasciaCasa(String token) => ref.read(reteProvider).chiama('POST', '/casa/api/logout', token: token).ignore();
}

final sessioneProvider = AsyncNotifierProvider<SessioneNotifier, Sessione?>(SessioneNotifier.new);

/// Le chiamate a Carta con l'accesso di chi è entrato. Un 401, da qualunque chiamata arrivi, chiude la sessione.
class ApiCarta {
  const ApiCarta(this._rete, this._sessione, this._scaduta);

  final Rete _rete;
  final Sessione _sessione;
  final void Function(String token) _scaduta;

  String get email => _sessione.email;

  Future<Map<String, dynamic>> chiama(String metodo, String percorso, [Map<String, dynamic>? corpo]) =>
      _conAccesso((token) => _rete.chiama(metodo, '/carta/api$percorso', token: token, corpo: corpo));

  /// Manda una foto o un PDF com'è.
  Future<Map<String, dynamic>> mandaFile(String percorso, Uint8List file, {String metodo = 'PUT'}) =>
      _conAccesso((token) => _rete.chiama(metodo, '/carta/api$percorso', token: token, file: file));

  /// Il contenuto di una foto, di un documento o di uno zip.
  Future<Uint8List> scarica(String percorso) =>
      _conAccesso((token) => _rete.scarica('/carta/api$percorso', token: token));

  Future<T> _conAccesso<T>(Future<T> Function(String token) richiesta) async {
    try {
      return await richiesta(_sessione.token);
    } on ErroreRete catch (e) {
      if (e.tipo == TipoErrore.sessione) _scaduta(_sessione.token);
      rethrow;
    }
  }
}

/// Null finché non è entrato nessuno. Cambia a ogni accesso, e con lui tutto quello che ne dipende.
final apiProvider = Provider<ApiCarta?>((ref) {
  final sessione = ref.watch(sessioneProvider.select((s) => s.value));
  if (sessione == null) return null;
  return ApiCarta(ref.watch(reteProvider), sessione, ref.read(sessioneProvider.notifier).scaduta);
});
