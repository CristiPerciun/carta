import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'schermo_altrove.dart' if (dart.library.js_interop) 'schermo_web.dart' as qui;

/// Vero: lo schermo non si spegne da solo, se il browser lo permette. Alla cassa la scheda deve restare accesa mentre la si
/// legge. Nei test si sostituisce.
final schermoAccesoProvider = Provider<void Function(bool acceso)>((ref) => qui.schermoAcceso);
