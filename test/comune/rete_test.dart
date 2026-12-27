import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:carta/comune/rete.dart';

/// Un client che non risponde mai, e che si ricorda la richiesta com'era.
class Muto extends http.BaseClient {
  late http.BaseRequest richiesta;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    richiesta = request;
    return Completer<http.StreamedResponse>().future;
  }
}

/// Un client che risponde a metà: i dati cominciano ad arrivare e poi si fermano.
class Interrotto extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final dati = StreamController<List<int>>()..add(utf8.encode('{"ok":'));
    return http.StreamedResponse(dati.stream, 200);
  }
}

/// Un client che manda un file un pezzo alla volta, con [pausa] tra l'uno e l'altro.
class Lento extends http.BaseClient {
  Lento(this.pezzi, this.pausa);

  final int pezzi;
  final Duration pausa;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async => http.StreamedResponse(() async* {
    for (var i = 0; i < pezzi; i++) {
      await Future<void>.delayed(pausa);
      yield [i];
    }
  }(), 200);
}

Future<ErroreRete> errore(int codice, String corpo) async {
  final rete = Rete(MockClient((_) async => http.Response.bytes(utf8.encode(corpo), codice)));
  try {
    await rete.chiama('GET', '/carta/api/avvio');
  } on ErroreRete catch (e) {
    return e;
  }
  fail('$codice doveva essere un errore');
}

void main() {
  test('manda metodo, indirizzo, accesso e JSON, e legge gli accenti', () async {
    late http.Request vista;
    final rete = Rete(
      MockClient((r) async {
        vista = r;
        return http.Response.bytes(utf8.encode('{"descrizione": "Caffè 🍕"}'), 200);
      }),
    );
    final j = await rete.chiama('PUT', '/carta/api/spese/a1', token: 'chiave', corpo: {'descrizione': 'Caffè'});
    expect(j, {'descrizione': 'Caffè 🍕'});
    expect((vista.method, vista.url.path), ('PUT', '/carta/api/spese/a1'));
    expect(vista.headers['authorization'], 'Bearer chiave');
    expect(vista.headers['content-type'], startsWith('application/json'));
    expect(jsonDecode(utf8.decode(vista.bodyBytes)), {'descrizione': 'Caffè'});
  });

  test('ogni codice ha il suo errore, come in API.md', () async {
    const attesi = {
      400: TipoErrore.rifiutata,
      401: TipoErrore.sessione,
      403: TipoErrore.nonAmmesso,
      404: TipoErrore.rifiutata,
      422: TipoErrore.rifiutata,
      429: TipoErrore.guasto,
      500: TipoErrore.guasto,
      502: TipoErrore.guasto,
      503: TipoErrore.guasto,
      504: TipoErrore.guasto,
    };
    for (final MapEntry(key: codice, value: tipo) in attesi.entries) {
      final e = await errore(codice, '{"detail": "La frase del server"}');
      expect((e.tipo, e.messaggio), (tipo, 'La frase del server'), reason: '$codice');
    }
  });

  test('senza una frase del server ne dice una sua, corta e in italiano', () async {
    for (final corpo in [
      '<html>502 Bad Gateway</html>',
      '',
      '{}',
      '{"detail": ""}',
      '{"detail": [{"msg": "x"}]}',
      '[]',
    ]) {
      for (final codice in [400, 401, 403, 500]) {
        final e = await errore(codice, corpo);
        expect(e.messaggio, allOf(isNotEmpty, isNot(contains('html')), endsWith('.')), reason: '$codice $corpo');
        expect('$e', e.messaggio);
      }
    }
  });

  test('una risposta buona che non è un oggetto JSON è un guasto, non un successo', () async {
    for (final corpo in ['<!DOCTYPE html>', '[]', 'null', '']) {
      expect((await errore(200, corpo)).tipo, TipoErrore.guasto, reason: corpo);
    }
  });

  test('se non risponde nessuno passa da solo', () async {
    final rete = Rete(MockClient((_) async => throw http.ClientException('Failed to fetch')));
    await expectLater(
      rete.chiama('GET', '/carta/api/avvio'),
      throwsA(isA<ErroreRete>().having((e) => (e.tipo, e.passa), 'tipo', (TipoErrore.assente, true))),
    );
  });

  test('dopo 12 secondi lascia perdere, e annulla la richiesta perché non arrivi più tardi', () {
    fakeAsync((async) {
      final client = Muto();
      ErroreRete? errore;
      var annullata = false;
      Rete(client)
          .chiama('GET', '/carta/api/avvio')
          .then(
            (_) {},
            onError: (Object e) {
              errore = e as ErroreRete;
            },
          );
      async.flushMicrotasks();
      (client.richiesta as http.Abortable).abortTrigger!.then((_) => annullata = true);
      async.elapse(const Duration(milliseconds: 11900));
      expect((errore, annullata), (null, false));
      async.elapse(const Duration(milliseconds: 200));
      expect(errore?.tipo, TipoErrore.assente);
      expect(annullata, isTrue);
      expect(async.pendingTimers, isEmpty);
    });
  });

  test('anche se la risposta comincia e poi si ferma', () {
    fakeAsync((async) {
      Object? errore;
      Rete(Interrotto())
          .chiama('GET', '/carta/api/avvio')
          .then(
            (_) {},
            onError: (Object e) {
              errore = e;
            },
          );
      async.elapse(const Duration(seconds: 13));
      expect(errore, isA<ErroreRete>().having((e) => e.tipo, 'tipo', TipoErrore.assente));
    });
  });

  test('un file grande può metterci minuti, se continua ad arrivare; se si ferma no', () {
    fakeAsync((async) {
      final esiti = <Object>[];
      void scarica(http.Client client) =>
          Rete(client).scarica('/carta/api/esporta').then(esiti.add, onError: (Object e) => esiti.add(e));

      scarica(Lento(10, const Duration(seconds: 60)));
      async.elapse(const Duration(minutes: 11));
      expect(esiti.single, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]);

      esiti.clear();
      scarica(Lento(2, const Duration(seconds: 100)));
      async.elapse(const Duration(seconds: 91));
      expect(esiti.single, isA<ErroreRete>().having((e) => e.tipo, 'tipo', TipoErrore.assente));
    });
  });
}
