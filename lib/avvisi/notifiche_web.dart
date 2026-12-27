import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import '../comune/rete.dart';
import 'notifiche.dart';

Notifiche notifiche() => const NotificheWeb();

/// Quelle del browser: le riceve `sw.js`, anche ad app chiusa.
class NotificheWeb implements Notifiche {
  const NotificheWeb();

  /// Il servizio di consegna è fuori casa e può non rispondere mai.
  static const _attesa = Duration(seconds: 20);

  static bool get _iphone => defaultTargetPlatform == TargetPlatform.iOS;

  static bool get _dallaHome =>
      web.window.matchMedia('(display-mode: standalone)').matches ||
      web.window.navigator.getProperty<JSAny?>('standalone'.toJS).dartify() == true;

  @override
  String get nome => switch (defaultTargetPlatform) {
    TargetPlatform.iOS => web.window.navigator.platform.contains('iPhone') ? 'iPhone' : 'iPad',
    TargetPlatform.android => 'Android',
    _ => 'Computer',
  };

  @override
  Permesso get permesso {
    final ciSono = ['Notification', 'PushManager', 'ServiceWorker'].every((n) => globalContext.has(n));
    // Senza un collegamento sicuro il browser non dà a nessuno il pezzo che li riceve
    if (!ciSono || !web.window.isSecureContext) {
      return _iphone && !_dallaHome ? Permesso.soloDallaHome : Permesso.impossibile;
    }
    return _detto(web.Notification.permission);
  }

  static Permesso _detto(String permesso) => switch (permesso) {
    'granted' => Permesso.dato,
    'denied' => Permesso.negato,
    _ => Permesso.daChiedere,
  };

  @override
  Future<Permesso> chiedi() async {
    await web.Notification.requestPermission().toDart;
    return permesso;
  }

  @override
  Future<Map<String, dynamic>> iscrivi(String chiave) async {
    // Alla prima visita sw.js sta ancora scaricando l'app
    final registrazione = await _entro(
      web.window.navigator.serviceWorker.ready,
      "L'app si sta ancora sistemando su questo dispositivo: riprova tra un minuto.",
    );
    final server = base64Url.decode(base64Url.normalize(chiave));
    final gia = await registrazione.pushManager.getSubscription().toDart;
    if (gia != null) {
      final sua = gia.options.applicationServerKey?.toDart.asUint8List();
      if (listEquals(sua, server)) return _json(gia);
      await gia.unsubscribe().toDart; // con una chiave vecchia il server non potrebbe più scriverci
    }
    return _json(
      await _entro(
        registrazione.pushManager.subscribe(
          web.PushSubscriptionOptionsInit(userVisibleOnly: true, applicationServerKey: server.toJS),
        ),
        'Il servizio che consegna gli avvisi non risponde: riprova tra poco.',
      ),
    );
  }

  static Future<T> _entro<T extends JSAny?>(JSPromise<T> promessa, String seNo) async {
    try {
      return await promessa.toDart.timeout(_attesa);
    } catch (_) {
      throw ErroreRete(TipoErrore.assente, seNo);
    }
  }

  static Map<String, dynamic> _json(web.PushSubscription iscrizione) {
    String testo(String nome) => base64Url.encode(iscrizione.getKey(nome)!.toDart.asUint8List()).replaceAll('=', '');
    return {
      'endpoint': iscrizione.endpoint,
      'keys': {'p256dh': testo('p256dh'), 'auth': testo('auth')},
    };
  }

  @override
  Future<void> disiscrivi() async {
    try {
      await _via().timeout(const Duration(seconds: 3));
    } catch (_) {
      // non c'è niente da togliere, o il browser non vuole: il server se ne accorge al primo avviso che torna indietro
    }
  }

  static Future<void> _via() async {
    final registrazione = await web.window.navigator.serviceWorker.getRegistration().toDart;
    final iscrizione = await registrazione?.pushManager.getSubscription().toDart;
    await iscrizione?.unsubscribe().toDart;
  }
}
