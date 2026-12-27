// Quello che serve a provare la coda delle foto sul banco di test/stato: gli scontrini nel server finto, e il telefono
// visto dalla parte delle foto.
import 'dart:convert';
import 'dart:typed_data';

import 'package:carta/comune/file.dart';
import 'package:carta/scontrini/coda_foto.dart';

import '../stato/banco.dart';
import 'server_scontrini.dart';

export '../stato/banco.dart';
export 'server_scontrini.dart' hide scontrino;

/// Aggiunge gli scontrini al server del banco. Quelli arrivati per intero compaiono in «Ti aspettano», come sul vero.
ServerScontrini conScontrini(ServerFinto server) {
  final s = ServerScontrini(spese: server.spese, tolte: server.tolte)..progetti = server.progetti.keys.toSet();
  server.parti.add((r, dove) {
    s.progetti = server.progetti.keys.toSet();
    final risposta = s.rispondi(r, dove);
    for (final x in [...server.spese.values]) {
      if (x['scontrino'] != null) server.mettiSpesa(Spesa.daJson(x)); // anche queste hanno un posto nel mese
    }
    server.attese
      ..clear()
      ..addAll([
        for (final x in s.scontrini.values)
          if (const {'da_leggere', 'letto', 'illeggibile'}.contains(x['stato']) &&
              s.pezzi[x['id']]?.length == x['attesi'])
            {
              'tipo': 'scontrino',
              'id': x['id'],
              'titolo': x['nome'] ?? 'Scontrino',
              'importo': x['totale'],
              'data': x['data'] ?? '2027-01-16',
              'stato': x['stato'],
            },
      ]);
    return risposta;
  });
  return s;
}

/// Una foto finta: quello che conta è che arrivi proprio lei.
FileScelto foto(String che) =>
    FileScelto(byte: Uint8List.fromList(utf8.encode('foto $che')), nome: '$che.jpg', tipo: 'image/jpeg');

String contenuto(Uint8List? byte) => byte == null ? 'manca' : utf8.decode(byte).replaceFirst('foto ', '');

extension DelleFoto on Telefono {
  /// Una schermata che guarda il mese e anche le foto in coda.
  void guardaTutto() {
    guarda();
    c.listen(codaFotoProvider, (_, _) {});
  }

  CodaFotoNotifier get codaFoto => c.read(codaFotoProvider.notifier);
  List<FotoInCoda> get fotoInCoda => c.read(codaFotoProvider);

  /// Quello che c'è scritto sul telefono, senza guardare quello che l'app ha in memoria.
  Iterable<String> get chiaviDelleFoto => deposito.voci.keys.where((k) => k.startsWith('foto/'));
}
