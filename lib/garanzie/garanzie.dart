// Le garanzie sul telefono: si vedono anche senza rete, com'erano l'ultima volta; per cambiarle serve il Raspberry.
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/file.dart';
import '../comune/oggi.dart';
import '../comune/rete.dart';
import '../spese/archivio.dart';
import '../spese/ricordato.dart';
import 'garanzia.dart';

class _Tutte extends Ricordato<List<Garanzia>> {
  @override
  String get percorso => '/garanzie';

  @override
  List<Garanzia> capisci(Map<String, dynamic> risposta) => [
    for (final g in risposta['garanzie'] as List<dynamic>) Garanzia.daJson(g as Map<String, dynamic>),
  ];
}

final _tutteProvider = AsyncNotifierProvider.autoDispose<_Tutte, Letto<List<Garanzia>>>(
  _Tutte.new,
  retry: (_, _) => null,
);

/// Prima quella che finisce prima; in fondo quelle finite, dall'ultima. [vecchia] se adesso il server non risponde.
typedef VistaGaranzie = ({List<Garanzia> garanzie, DateTime quando, bool vecchia});

/// Errore (ErroreRete) solo se non c'è niente da mostrare.
final vistaGaranzieProvider = Provider.autoDispose<AsyncValue<VistaGaranzie>>((ref) {
  final letto = ref.watch(_tutteProvider);
  final muto = ref.watch(ricordoProvider.select((r) => r.erroreAvvio != null));
  if (letto.value case final l?) {
    return AsyncData((garanzie: l.dati, quando: l.quando, vecchia: letto.hasError || muto));
  }
  return letto.hasError && !letto.isLoading ? AsyncError(letto.error!, StackTrace.empty) : const AsyncLoading();
});

/// Una sola, o null se non c'è. Finché si sta rileggendo non si dice che non c'è: può essere appena nata.
final garanziaProvider = Provider.autoDispose.family<AsyncValue<Garanzia?>, String>((ref, id) {
  final vista = ref.watch(vistaGaranzieProvider), legge = ref.watch(_tutteProvider.select((l) => l.isLoading));
  return switch (vista) {
    AsyncData(:final value) => switch (value.garanzie.where((g) => g.id == id).firstOrNull) {
      null when legge => const AsyncLoading(),
      final g => AsyncData(g),
    },
    AsyncError(:final error) => AsyncError(error, StackTrace.empty),
    _ => const AsyncLoading(),
  };
});

/// Quelle nate da uno scontrino, o da una spesa scritta a mano. Vuota anche finché non si sa.
final garanzieDiProvider = Provider.autoDispose.family<List<Garanzia>, ({String? scontrino, String? spesa})>(
  (ref, chi) => [
    for (final g in ref.watch(vistaGaranzieProvider).value?.garanzie ?? const <Garanzia>[])
      if (chi.scontrino != null && g.scontrino == chi.scontrino || chi.spesa != null && g.spesa == chi.spesa) g,
  ],
);

// ---------------------------------------------------------------------- quello che si cambia

/// Quando si sta cambiando [g]: il servizio tiene la versione più recente, e questa deve esserlo anche se l'orologio del
/// telefono è indietro.
int dopoDi(WidgetRef ref, Garanzia g) => max(ref.read(oraProvider)().millisecondsSinceEpoch, g.modificata + 1);

/// Le modifiche. Vogliono il server: finiscono quando ha risposto e l'elenco è stato riletto, e se non va lanciano
/// [ErroreRete] con la frase da mostrare.
final garanzieProvider = Provider<Garanzie>(Garanzie.new);

class Garanzie {
  const Garanzie(this._ref);

  final Ref _ref;

  Future<void> salva(Garanzia g) => _cambia((api) => api.chiama('PUT', '/garanzie/${g.id}', g.corpo()));

  /// Con lei se ne vanno i suoi documenti; lo scontrino resta con la sua spesa.
  Future<void> togli(String id) => _cambia((api) => api.chiama('DELETE', '/garanzie/$id'));

  /// [id] lo fa chi chiama, e resta lo stesso se si riprova: il documento non entra due volte.
  Future<void> aggiungi(FileScelto file, {required String id, required String genere, required String garanzia}) =>
      _cambia(
        (api) => api.mandaFile(
          Uri(
            path: '/file/$id',
            queryParameters: {'genere': genere, 'nome': file.nome, 'garanzia': garanzia},
          ).toString(),
          file.byte,
        ),
      );

  Future<void> togliDocumento(String id) => _cambia((api) => api.chiama('DELETE', '/file/$id'));

  /// Rilegge l'elenco. Non lancia: se non va, la vista lo dice.
  Future<void> rileggi() async {
    _ref.invalidate(_tutteProvider);
    await _ref.read(_tutteProvider.future).then((_) {}, onError: (_) {});
  }

  Future<void> _cambia(Future<Object?> Function(ApiCarta api) che) async {
    await che(_ref.read(apiProvider) ?? (throw accessoScaduto));
    await rileggi();
  }
}
