import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'eventi.dart';
import 'giorno.dart';

/// L'orologio. Nei test si sostituisce.
final oraProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Il giorno di oggi. Cambia da solo a mezzanotte e quando si torna sull'app. Nei test si sostituisce.
final oggiProvider = Provider<DateTime>((ref) {
  final ora = ref.watch(oraProvider);
  final adesso = ora(), oggi = giorno(adesso);
  final mezzanotte = Timer(piuGiorni(oggi, 1).difference(adesso), ref.invalidateSelf);
  ref.onDispose(mezzanotte.cancel);
  // Con l'app in sottofondo il telefono ferma i timer: la mezzanotte può essere passata senza accorgersene
  final ascolto = ref.watch(risveglioProvider).listen((_) {
    if (giorno(ora()) != oggi) ref.invalidateSelf();
  });
  ref.onDispose(ascolto.cancel);
  return oggi;
});
