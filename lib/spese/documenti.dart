// I documenti aggiunti a una spesa: la fattura, la prova del pagamento, quello che serve.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/rete.dart';
import 'ricordato.dart';

@immutable
class Documento {
  const Documento({required this.id, required this.genere, required this.nome, this.tipo = ''});

  factory Documento.daJson(Map<String, dynamic> j) => Documento(
    id: j['id'] as String,
    genere: j['genere'] as String,
    nome: j['nome'] as String? ?? '',
    tipo: j['tipo'] as String? ?? '',
  );

  /// [genere]: fattura, bonifico (la prova del pagamento, qualunque sia), foto, altro. [tipo]: image/jpeg o application/pdf;
  /// vuoto nella pagina di un progetto, dove non si apre.
  final String id, genere, nome, tipo;

  bool get pdf => tipo == 'application/pdf';
}

/// Quelli di una spesa scritta a mano, com'è adesso sul Raspberry. Quelli di uno scontrino arrivano con lui.
final documentiSpesaProvider = FutureProvider.autoDispose.family<List<Documento>, String>((ref, spesa) async {
  final api = ref.watch(apiProvider);
  if (api == null) throw accessoScaduto;
  final j = await api.chiama('GET', '/spese/$spesa/documenti');
  return Rete.capisci(
    () => [for (final d in j['documenti'] as List<dynamic>) Documento.daJson(d as Map<String, dynamic>)],
  );
}, retry: (_, _) => null);
