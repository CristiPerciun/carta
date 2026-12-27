// La password tenuta su questo dispositivo, se chi entra lo chiede. Sta scritta cifrata, e la chiave la custodisce il
// browser: nemmeno l'app la può leggere, può solo usarla. Copiando altrove i dati dell'app la password non si riapre.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/deposito.dart';
import 'cassaforte_altrove.dart' if (dart.library.js_interop) 'cassaforte_web.dart' as qui;

/// Cifra e decifra con una chiave che non esce da questo dispositivo.
abstract interface class Cassaforte {
  Future<String> chiudi(String testo);

  /// Null se non si apre: la chiave non c'è più, o il testo è rovinato.
  Future<String?> apri(String chiuso);
}

/// Nei test si sostituisce.
final cassaforteProvider = Provider<Cassaforte>((ref) => qui.apriCassaforte());

typedef Credenziali = ({String email, String password});

final passwordSalvataProvider = Provider<PasswordSalvata>(
  (ref) => PasswordSalvata(ref.watch(depositoProvider), ref.watch(cassaforteProvider)),
);

class PasswordSalvata {
  const PasswordSalvata(this._deposito, this._cassaforte);

  final Deposito _deposito;
  final Cassaforte _cassaforte;

  /// Non comincia con un'email: uscendo dall'account resta, perché serve proprio a rientrare.
  static const _voce = 'password';

  /// Quella salvata, o null se non c'è o non si riesce più ad aprire.
  Future<Credenziali?> leggi() async {
    try {
      final voce = (await _deposito.leggi(_voce))[_voce];
      if (voce == null) return null;
      final j = jsonDecode(voce) as Map<String, dynamic>;
      final password = await _cassaforte.apri(j['password'] as String);
      return password == null ? null : (email: j['email'] as String, password: password);
    } catch (_) {
      return null; // si scrive a mano, come se non fosse mai stata salvata
    }
  }

  /// Al posto di quella di prima, se c'era. Lancia se il dispositivo non ci riesce.
  Future<void> salva(String email, String password) async => _deposito.scrivi({
    _voce: jsonEncode({'email': email, 'password': await _cassaforte.chiudi(password)}),
  });

  Future<void> dimentica() => _deposito.scrivi({_voce: null});
}
