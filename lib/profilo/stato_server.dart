import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/rete.dart';

/// Come sta il server: soprattutto se la copia di sicurezza si fa davvero, e se sa leggere gli scontrini (GET /stato).
@immutable
class StatoServer {
  const StatoServer({
    this.versione = '',
    this.copiaAttiva = false,
    this.dove,
    this.ultima,
    this.copie = 0,
    this.prova,
    this.errore,
    this.lettura,
  });

  factory StatoServer.daJson(Map<String, dynamic> j) {
    final copia = j['copia'] as Map<String, dynamic>;
    DateTime? momento(Object? secondi) =>
        secondi is num ? DateTime.fromMillisecondsSinceEpoch((secondi * 1000).round()) : null;
    return StatoServer(
      versione: j['versione'] as String,
      copiaAttiva: copia['attiva'] as bool,
      dove: copia['dove'] as String?,
      ultima: momento(copia['ultima']),
      copie: copia['copie'] as int? ?? 0,
      prova: momento(copia['prova']),
      errore: copia['errore'] as String?,
      lettura: j['lettura'] as bool?,
    );
  }

  final String versione;
  final bool copiaAttiva;

  /// «cloud», «cartella» o null.
  final String? dove;

  /// L'ultima copia riuscita, e l'ultima volta che una copia è stata riaperta e controllata.
  final DateTime? ultima, prova;
  final int copie;
  final String? errore;

  /// Falso se gli scontrini si compilano a mano, null se il server non lo dice.
  final bool? lettura;
}

/// Errore (ErroreRete) se il server non risponde: si dice subito, senza i tentativi che Riverpod farebbe da solo.
final statoServerProvider = FutureProvider.autoDispose<StatoServer>((ref) async {
  final api = ref.watch(apiProvider);
  if (api == null) throw const ErroreRete(TipoErrore.sessione, "L'accesso è scaduto: entra di nuovo.");
  final risposta = await api.chiama('GET', '/stato');
  return Rete.capisci(() => StatoServer.daJson(risposta));
}, retry: (_, _) => null);
