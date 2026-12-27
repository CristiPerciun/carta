// Il browser e la parte degli avvisi del server, finti. Quella del server si aggancia a ServerFinto (test/stato/banco.dart).
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:carta/avvisi/notifiche.dart';
import 'package:carta/comune/rete.dart';

import '../stato/banco.dart' show ServerFinto;

class FinteNotifiche implements Notifiche {
  FinteNotifiche({this.permesso = Permesso.daChiedere, this.risposta = Permesso.dato, this.diario});

  @override
  Permesso permesso;

  /// Che cosa risponde chi usa il telefono alla domanda.
  Permesso risposta;

  /// Dove si scrive che cosa succede, insieme alle richieste del server: conta l'ordine.
  final List<String>? diario;

  /// L'indirizzo di adesso, e la chiave con cui è stato fatto.
  Map<String, dynamic>? iscrizione;
  String? _chiave;
  var _quante = 0;

  /// Il servizio di consegna non risponde.
  var ferme = false;

  @override
  String get nome => 'iPhone';

  @override
  Future<Permesso> chiedi() async {
    diario?.add('chiede');
    return permesso = risposta;
  }

  /// Il browser ha cambiato l'indirizzo da solo.
  void cambiaIndirizzo() => iscrizione = _nuova();

  Map<String, dynamic> _nuova() => {
    'endpoint': 'https://consegna.test/${++_quante}',
    'keys': {'p256dh': 'P$_quante', 'auth': 'A$_quante'},
  };

  @override
  Future<Map<String, dynamic>> iscrivi(String chiave) async {
    diario?.add('iscrive');
    if (ferme) throw const ErroreRete(TipoErrore.assente, 'Il servizio che consegna gli avvisi non risponde.');
    if (_chiave != chiave) iscrizione = null;
    _chiave = chiave;
    return iscrizione ??= _nuova();
  }

  @override
  Future<void> disiscrivi() async {
    diario?.add('disiscrive');
    iscrizione = null;
  }
}

class ServerAvvisi {
  ServerAvvisi(ServerFinto server) {
    server.parti.add(_rispondi);
  }

  var chiave = 'chiave-uno';
  final dispositivi = <String, Map<String, dynamic>>{};

  /// Gli indirizzi a cui il servizio di consegna non consegna più.
  final morti = <String>{};

  http.Response? _rispondi(http.Request r, String dove) {
    final p = dove.split('/').skip(1).toList();
    if (dove == '/avvisi') return _json({'chiave': chiave, 'dispositivi': dispositivi.length});
    if (p.first != 'dispositivi') return null;
    final id = p[1];
    if (p.length == 3) {
      final suo = dispositivi[id];
      if (suo == null) return _json({'detail': "Questo dispositivo non c'è"}, 400);
      final arrivato = !morti.contains((suo['iscrizione'] as Map<String, dynamic>)['endpoint']);
      if (!arrivato) dispositivi.remove(id);
      return _json({'arrivato': arrivato});
    }
    if (r.method == 'DELETE') {
      dispositivi.remove(id);
    } else {
      dispositivi[id] = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    }
    return _json({'ok': true});
  }

  http.Response _json(Object corpo, [int codice = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(corpo)), codice, headers: {'content-type': 'application/json'});
}
