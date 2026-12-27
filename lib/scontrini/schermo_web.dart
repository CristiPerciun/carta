import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

bool _serve = false, _ascolto = false;
web.WakeLockSentinel? _preso;

void schermoAcceso(bool acceso) {
  _serve = acceso;
  if (!acceso) {
    _preso?.release();
    _preso = null;
    return;
  }
  _prendi();
  if (_ascolto) return;
  _ascolto = true;
  // Passando a un'altra app il browser lo lascia andare: tornando si riprende
  web.document.addEventListener(
    'visibilitychange',
    // con le graffe: una funzione che torna un Future non può passare al browser
    ((web.Event _) {
      _prendi();
    }).toJS,
  );
}

Future<void> _prendi() async {
  if (!_serve || web.document.visibilityState != 'visible') return;
  if (!(web.window.navigator as JSObject).has('wakeLock')) return;
  try {
    final preso = await web.window.navigator.wakeLock.request('screen').toDart;
    // Intanto si può essere già usciti dalla scheda
    _serve ? _preso = preso : preso.release();
  } catch (_) {
    // il browser non vuole, per esempio con la batteria quasi scarica: lo schermo si spegnerà come al solito
  }
}
