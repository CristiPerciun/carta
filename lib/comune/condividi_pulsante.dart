// Un file che il server mette insieme quando glielo si chiede, come uno zip. Si prende in due tocchi: con il primo lo si
// prepara, e può metterci un minuto; con il secondo lo si salva o si condivide. In un tocco solo iPhone non lo darebbe:
// apre «Condividi» subito dopo un tocco, e non quando il file è arrivato.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import 'condividi.dart';
import 'icone.dart';
import 'parti.dart';
import 'tema.dart';

/// Da dove si prende, e che cosa c'è dentro: quando [contenuto] cambia, il file pronto non va più bene.
typedef DaPreparare = ({String percorso, String contenuto});

/// Il file: null finché nessuno lo chiede. Va avanti anche se si lascia la pagina, e chi torna lo trova pronto.
final _preparatoProvider = NotifierProvider.autoDispose.family<_Preparato, AsyncValue<Uint8List?>, DaPreparare>(
  _Preparato.new,
);

class _Preparato extends Notifier<AsyncValue<Uint8List?>> {
  _Preparato(this.che);

  final DaPreparare che;

  /// Dopo un po' si butta: tiene occupata la memoria, e intanto i dati possono essere cambiati.
  static const _scade = Duration(minutes: 10);

  @override
  AsyncValue<Uint8List?> build() {
    ref.watch(apiProvider); // se si esce, quello che era di chi è uscito non resta qui
    return const AsyncData(null);
  }

  Future<void> prepara() async {
    final ref = this.ref, api = ref.read(apiProvider);
    if (api == null || state.isLoading) return;
    final resta = ref.keepAlive();
    state = const AsyncLoading();
    final esito = await AsyncValue.guard<Uint8List?>(() => api.scarica(che.percorso));
    if (!ref.mounted) return;
    state = esito;
    if (esito.hasError) return resta.close(); // un guasto non aspetta nessuno: chi torna ricomincia
    final scadenza = Timer(_scade, () {
      resta.close();
      ref.invalidateSelf();
    });
    ref.onDispose(scadenza.cancel);
  }
}

class PulsanteRaccogli extends ConsumerStatefulWidget {
  const PulsanteRaccogli(
    this.scritta, {
    super.key,
    required this.che,
    required this.nome,
    required this.dentro,
    this.icona,
    this.alto = 48,
  });

  final String scritta;
  final DaPreparare che;

  /// Come si chiamerà il file: «Bagno - documenti.zip».
  final String nome;

  /// Che cosa c'è dentro, detto sotto il pulsante quando è pronto.
  final String dentro;
  final Icone? icona;
  final double alto;

  @override
  ConsumerState<PulsanteRaccogli> createState() => _PulsanteRaccogliState();
}

class _PulsanteRaccogliState extends ConsumerState<PulsanteRaccogli> {
  /// Perché non si è riusciti a darlo.
  String? _errore;

  void _prepara() {
    setState(() => _errore = null);
    ref.read(_preparatoProvider(widget.che).notifier).prepara();
  }

  Future<void> _prendi(Uint8List byte) async {
    if (_errore != null) setState(() => _errore = null);
    try {
      // Prima di ogni attesa: siamo ancora dentro il tocco
      await ref.read(condividiProvider)(byte, _comeFile(widget.nome), 'application/zip');
    } catch (e) {
      if (mounted) setState(() => _errore = fraseErrore(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = ref.watch(_preparatoProvider(widget.che)), byte = file.value;
    final sotto =
        _errore ??
        (file.isLoading
            ? 'Può volerci un minuto. Se esci di qui va avanti lo stesso.'
            : file.hasError
            ? fraseErrore(file.error)
            : byte == null
            ? null
            : widget.dentro);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pulsante(
          file.isLoading
              ? 'Raccolgo…'
              : byte == null
              ? widget.scritta
              : 'Pronta: salva o condividi',
          icona: widget.icona,
          alto: widget.alto,
          primario: byte != null,
          onTap: file.isLoading
              ? null
              : byte == null
              ? _prepara
              : () => _prendi(byte),
        ),
        FaPosto(
          child: SizedBox(
            width: double.infinity,
            child: sotto == null
                ? null
                : Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        sotto,
                        textAlign: TextAlign.center,
                        style: Stile.testo(13, colore: _errore != null || file.hasError ? Sistem.forte : Sistem.medio),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// I caratteri che un nome di file non può avere diventano spazi.
String _comeFile(String nome) => nome.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]+'), ' ').trim();
