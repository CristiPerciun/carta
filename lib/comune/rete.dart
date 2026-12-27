import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

enum TipoErrore {
  /// Nessuna risposta: niente rete, o il Raspberry è fermo. Passa da solo.
  assente,

  /// Il server ha risposto con un guasto suo (5xx). Passa da solo.
  guasto,

  /// 401: bisogna entrare di nuovo.
  sessione,

  /// 403: l'account di Casa è giusto, ma qui non ha un profilo.
  nonAmmesso,

  /// 400: così com'è non andrà mai bene.
  rifiutata,
}

class ErroreRete implements Exception {
  const ErroreRete(this.tipo, this.messaggio);

  final TipoErrore tipo;

  /// La frase da mostrare, in italiano.
  final String messaggio;

  /// Vero se conviene riprovare più tardi, senza che nessuno cambi niente.
  bool get passa => tipo == TipoErrore.assente || tipo == TipoErrore.guasto;

  @override
  String toString() => messaggio;
}

/// Con che cosa si parla al server. Nei test si sostituisce con un server finto.
final clientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final reteProvider = Provider<Rete>((ref) => Rete(ref.watch(clientProvider)));

/// Le chiamate al Raspberry, in JSON, sullo stesso indirizzo della pagina: `/quaderno/api/…` e `/casa/api/…`.
class Rete {
  const Rete(this._client);

  /// Dopo tanto così si considera che non risponda nessuno.
  static const attesa = Duration(seconds: 12);

  final http.Client _client;

  /// L'oggetto JSON della risposta. Ogni altro esito è un [ErroreRete], con la frase del server se ne ha una.
  Future<Map<String, dynamic>> chiama(
    String metodo,
    String percorso, {
    String? token,
    Map<String, dynamic>? corpo,
  }) async {
    final lascia = Completer<void>();
    final richiesta = http.AbortableRequest(metodo, Uri.base.resolve(percorso), abortTrigger: lascia.future);
    if (token != null) richiesta.headers['authorization'] = 'Bearer $token';
    if (corpo != null) {
      richiesta.headers['content-type'] = 'application/json';
      richiesta.body = jsonEncode(corpo);
    }

    final http.Response risposta;
    try {
      risposta = await _client.send(richiesta).then(http.Response.fromStream).timeout(attesa);
    } on Exception {
      // Una richiesta data per persa non deve arrivare al server più tardi, magari dopo una più nuova
      lascia.complete();
      throw const ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde: manca la rete, oppure è fermo.');
    }

    Object? json;
    try {
      json = jsonDecode(utf8.decode(risposta.bodyBytes));
    } on FormatException {
      // non è JSON: al posto di Quaderno ha risposto qualcos'altro, per esempio nginx
    }
    final codice = risposta.statusCode;
    if (codice >= 200 && codice < 300) return json is Map<String, dynamic> ? json : throw _nonCapita;
    final tipo = switch (codice) {
      401 => TipoErrore.sessione,
      403 => TipoErrore.nonAmmesso,
      // troppo lento o troppe richieste: la stessa chiamata più tardi va bene
      408 || 425 || 429 => TipoErrore.guasto,
      >= 400 && < 500 => TipoErrore.rifiutata,
      _ => TipoErrore.guasto,
    };
    final frase = json is Map<String, dynamic> ? json['detail'] : null;
    throw ErroreRete(tipo, frase is String && frase.trim().isNotEmpty ? frase : _frasi[tipo]!);
  }

  /// Legge una risposta con [come]. Se non è fatta come ci si aspetta è un guasto del server, non dell'app.
  static T capisci<T>(T Function() come) {
    try {
      return come();
    } catch (_) {
      throw _nonCapita;
    }
  }

  static const _nonCapita = ErroreRete(TipoErrore.guasto, 'Il Raspberry ha risposto in un modo che non capisco.');

  static const _frasi = {
    TipoErrore.guasto: 'Il Raspberry ha un problema. Riprova tra poco.',
    TipoErrore.sessione: "L'accesso è scaduto: entra di nuovo.",
    TipoErrore.nonAmmesso: 'Questo account non ha un profilo in Quaderno.',
    TipoErrore.rifiutata: 'Il Raspberry non ha accettato la richiesta.',
  };
}
