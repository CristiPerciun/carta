import 'deposito.dart';

Deposito apriDeposito() => DepositoMemoria();

/// Tiene tutto in memoria: per i test, e finché non c'è un'app nativa.
class DepositoMemoria implements Deposito {
  final voci = <String, String>{};

  @override
  Future<Map<String, String>> leggi(String prefisso) async => {
    for (final MapEntry(:key, :value) in voci.entries)
      if (key.startsWith(prefisso)) key: value,
  };

  @override
  Future<void> cambia(Iterable<String> chiavi, Map<String, String?> Function(Map<String, String> voci) come) async {
    final nuove = come({for (final k in chiavi) k: ?voci[k]});
    for (final MapEntry(:key, :value) in nuove.entries) {
      value == null ? voci.remove(key) : voci[key] = value;
    }
  }

  @override
  Future<void> proteggi() async {}
}
