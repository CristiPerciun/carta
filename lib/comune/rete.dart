import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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

/// Le chiamate al Raspberry, in JSON, sullo stesso indirizzo della pagina: `/carta/api/…` e `/casa/api/…`.
class Rete {
  const Rete(this._client);

  /// Dopo tanto silenzio si considera che non risponda nessuno.
  static const attesa = Duration(seconds: 12);

  final http.Client _client;

  /// Una foto, un PDF o uno zip possono metterci di più, con una rete lenta.
  static const attesaFile = Duration(seconds: 90);

  /// Mentre un file parte non si sente niente: per uno da 25 MB, da un megabit al secondo in su, ci vuole più di
  /// [attesaFile].
  static Duration attesaPer(int byte) => attesaFile + Duration(seconds: byte ~/ 125000);

  /// L'oggetto JSON della risposta. Ogni altro esito è un [ErroreRete], con la frase del server se ne ha una.
  /// Al posto di [corpo] si può mandare un [file] com'è.
  Future<Map<String, dynamic>> chiama(
    String metodo,
    String percorso, {
    String? token,
    Map<String, dynamic>? corpo,
    Uint8List? file,
  }) async {
    final risposta = await _manda(metodo, percorso, token, corpo, file, file == null ? attesa : attesaPer(file.length));
    final json = _json(risposta);
    return json is Map<String, dynamic> ? json : throw _nonCapita;
  }

  /// Il contenuto di un file del server.
  Future<Uint8List> scarica(String percorso, {String? token}) async =>
      (await _manda('GET', percorso, token, null, null, attesaFile)).bodyBytes;

  /// La risposta, se è andata bene.
  Future<http.Response> _manda(
    String metodo,
    String percorso,
    String? token,
    Map<String, dynamic>? corpo,
    Uint8List? file,
    Duration attesa,
  ) async {
    final lascia = Completer<void>();
    final richiesta = http.AbortableRequest(metodo, Uri.base.resolve(percorso), abortTrigger: lascia.future);
    if (token != null) richiesta.headers['authorization'] = 'Bearer $token';
    if (corpo != null) {
      richiesta.headers['content-type'] = 'application/json';
      richiesta.body = jsonEncode(corpo);
    } else if (file != null) {
      richiesta.headers['content-type'] = 'application/octet-stream';
      richiesta.bodyBytes = file;
    }

    // Il limite è sul silenzio, non sul totale: un file grande su una linea lenta ci mette quanto deve
    final silenzio = Completer<Never>();
    Timer? orologio;
    void aspetta() {
      orologio?.cancel();
      orologio = Timer(attesa, () {
        if (!silenzio.isCompleted) silenzio.completeError(TimeoutException(null, attesa));
      });
    }

    final http.Response risposta;
    try {
      aspetta();
      final arrivo = await Future.any([_client.send(richiesta), silenzio.future]);
      aspetta();
      final dati = arrivo.stream.map((pezzo) {
        aspetta();
        return pezzo;
      });
      final byte = await Future.any([http.ByteStream(dati).toBytes(), silenzio.future]);
      risposta = http.Response.bytes(byte, arrivo.statusCode, headers: arrivo.headers);
    } on Exception {
      // Una richiesta data per persa non deve arrivare al server più tardi, magari dopo una più nuova
      lascia.complete();
      throw const ErroreRete(TipoErrore.assente, 'Il Raspberry non risponde: manca la rete, oppure è fermo.');
    } finally {
      orologio?.cancel();
    }

    final codice = risposta.statusCode;
    if (codice >= 200 && codice < 300) return risposta;
    final json = _json(risposta);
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

  /// Null se non è JSON: al posto di Carta ha risposto qualcos'altro, per esempio nginx.
  static Object? _json(http.Response risposta) {
    try {
      return jsonDecode(utf8.decode(risposta.bodyBytes));
    } on FormatException {
      return null;
    }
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
    TipoErrore.nonAmmesso: 'Questo account non ha un profilo in Carta.',
    TipoErrore.rifiutata: 'Il Raspberry non ha accettato la richiesta.',
  };
}
