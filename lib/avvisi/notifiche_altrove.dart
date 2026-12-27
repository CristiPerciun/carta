import 'notifiche.dart';

Notifiche notifiche() => const _Nessuna();

/// Fuori dal web per ora non ce ne sono: l'app nativa metterà qui le sue.
class _Nessuna implements Notifiche {
  const _Nessuna();

  @override
  String get nome => 'Altro';

  @override
  Permesso get permesso => Permesso.impossibile;

  @override
  Future<Permesso> chiedi() async => permesso;

  @override
  Future<Map<String, dynamic>> iscrivi(String chiave) => throw UnsupportedError('qui gli avvisi non ci sono');

  @override
  Future<void> disiscrivi() async {}
}
