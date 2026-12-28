import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/file.dart';
import '../comune/rete.dart';
import 'spesa.dart';

/// Scegliere un documento e mandarlo, per i fogli che ne tengono un elenco. Quello che non è partito resta lì: riprovando non
/// va scelto di nuovo, e il suo id è lo stesso, così non entra due volte.
mixin MandaDocumento<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  ({FileScelto file, String genere, String id})? daMandare;
  bool lavoro = false;

  /// Che cosa non è andato.
  String? errore;

  /// Come lo si manda. Lancia [ErroreRete] se non va.
  Future<void> manda(FileScelto file, {required String id, required String genere});

  Future<void> scegliDocumento(String genere, {int massimo = pesoMassimo}) async {
    // Subito, dentro il tocco: se no iPhone non apre niente
    final scelta = ref.read(prendiFileProvider)(massimo: massimo);
    setState(() {
      daMandare = null;
      errore = null;
    });
    try {
      final file = await scelta;
      if (file == null || !mounted) return;
      daMandare = (file: file, genere: genere, id: nuovoId());
    } on ErroreFile catch (e) {
      if (mounted) setState(() => errore = e.messaggio);
      return;
    }
    await mandaScelto();
  }

  Future<void> mandaScelto() async {
    final d = daMandare!, errore = await fai(() => manda(d.file, id: d.id, genere: d.genere));
    // Rifiutato: rimandarlo uguale non serve, va scelto un altro file
    if (mounted && (errore == null || !errore.passa)) setState(() => daMandare = null);
  }

  /// L'errore, se non è andata: la sua frase resta in [errore].
  Future<ErroreRete?> fai(Future<void> Function() che) async {
    setState(() {
      lavoro = true;
      errore = null;
    });
    ErroreRete? andata;
    try {
      await che();
    } on ErroreRete catch (e) {
      andata = e;
    }
    if (mounted) {
      setState(() {
        lavoro = false;
        errore = andata?.messaggio;
      });
    }
    return andata;
  }
}
