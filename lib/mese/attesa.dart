import 'package:flutter/foundation.dart';

import '../comune/giorno.dart';

enum TipoAttesa { scontrino, scadenza, reso }

/// Una riga di «Ti aspettano»: uno scontrino da confermare, una bolletta senza importo, un reso che finisce.
@immutable
class Attesa {
  const Attesa({required this.tipo, required this.id, required this.titolo, this.importo, this.data});

  factory Attesa.daJson(Map<String, dynamic> j) => Attesa(
    tipo: TipoAttesa.values.byName(j['tipo'] as String),
    id: j['id'] as String,
    titolo: j['titolo'] as String,
    importo: j['importo'] as int?,
    data: j['data'] is String ? daIso(j['data'] as String) : null,
  );

  final TipoAttesa tipo;
  final String id, titolo;

  /// In centesimi, quando si sa.
  final int? importo;

  /// Dello scontrino, della scadenza o l'ultimo giorno per il reso.
  final DateTime? data;

  Map<String, dynamic> toJson() => {
    'tipo': tipo.name,
    'id': id,
    'titolo': titolo,
    'importo': importo,
    'data': data == null ? null : iso(data!),
  };
}
