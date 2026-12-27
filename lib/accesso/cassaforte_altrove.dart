import 'password_salvata.dart';

Cassaforte apriCassaforte() => CassaforteMemoria();

/// Per i test, e finché non c'è un'app nativa: quello che si chiude resta in memoria, e fuori ne va solo il numero.
class CassaforteMemoria implements Cassaforte {
  final _dentro = <String>[];

  @override
  Future<String> chiudi(String testo) async {
    _dentro.add(testo);
    return '${_dentro.length - 1}';
  }

  @override
  Future<String?> apri(String chiuso) async => _dentro.elementAtOrNull(int.tryParse(chiuso) ?? _dentro.length);
}
