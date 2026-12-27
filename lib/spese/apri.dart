import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../comune/giorno.dart';
import 'spesa.dart';

/// Dove si va toccando una spesa, da qualunque elenco: se è nata da uno scontrino si guarda lo scontrino, se no si
/// corregge. Un rimborso porta allo scontrino della sua spesa solo se lo dice chi chiama, con [scontrino].
void apriSpesa(BuildContext context, Spesa spesa, {String? scontrino}) =>
    apri(context, id: spesa.id, data: spesa.data, scontrino: scontrino ?? spesa.scontrino);

void apri(BuildContext context, {required String id, required DateTime data, String? scontrino}) =>
    context.push(scontrino == null ? '/spesa/${AnnoMese.di(data)}/$id' : '/scontrino/$scontrino/spesa');
