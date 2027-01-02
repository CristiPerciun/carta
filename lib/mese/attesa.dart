import 'package:flutter/foundation.dart';

import '../comune/giorno.dart';
import '../scontrini/scontrino.dart';

enum TipoAttesa { scontrino, scadenza, reso }

/// Una riga di «Ti aspettano»: uno scontrino o un reso da confermare, una bolletta senza importo, un reso che finisce.
@immutable
class Attesa {
  const Attesa({
    required this.tipo,
    required this.id,
    required this.titolo,
    this.importo,
    this.data,
    this.stato,
    this.diUnReso = false,
    this.articoli,
    this.comprati,
  });

  /// Null se è di un tipo che questa versione non conosce: il server può essere più nuovo dell'app, che allora mostra il
  /// resto.
  static Attesa? daJson(Map<String, dynamic> j) {
    final tipo = TipoAttesa.values.asNameMap()[j['tipo']];
    if (tipo == null) return null;
    return Attesa(
      tipo: tipo,
      id: j['id'] as String,
      titolo: j['titolo'] as String,
      importo: j['importo'] as int?,
      data: j['data'] is String ? daIso(j['data'] as String) : null,
      stato: StatoScontrino.da(j['stato']),
      diUnReso: j['genere'] == 'reso',
      articoli: j['articoli'] as int?,
      comprati: j['comprati'] is String ? daIso(j['comprati'] as String) : null,
    );
  }

  final TipoAttesa tipo;
  final String id, titolo;

  /// In centesimi, quando si sa.
  final int? importo;

  /// Dello scontrino, della scadenza o l'ultimo giorno per il reso.
  final DateTime? data;

  /// Di uno scontrino: a che punto è.
  final StatoScontrino? stato;

  /// Vero se non è di un acquisto, ma quello che il negozio dà quando si rende qualcosa.
  final bool diUnReso;

  /// Di un reso: quanti articoli sono, e quando si erano comprati se si sa di quale scontrino è.
  final int? articoli;
  final DateTime? comprati;

  Map<String, dynamic> toJson() => {
    'tipo': tipo.name,
    'id': id,
    'titolo': titolo,
    'importo': importo,
    'data': data == null ? null : iso(data!),
    'stato': stato?.codice,
    if (diUnReso) ...{'genere': 'reso', 'articoli': articoli, 'comprati': comprati == null ? null : iso(comprati!)},
  };
}
