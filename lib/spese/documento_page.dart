import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../garanzie/garanzie.dart';
import '../scontrini/foto_page.dart';
import '../scontrini/scontrino.dart';
import '../scontrini/scontrino_aperto.dart';
import 'cornice.dart';
import 'documenti.dart';

/// I documenti tra cui cercarlo: l'id, il tipo e il nome.
typedef _Tutti = Iterable<(String id, String tipo, String nome)>;

/// Un documento di una garanzia, di una spesa o di uno scontrino: la foto a tutto schermo, da ingrandire; un PDF si apre fuori da
/// qui.
class DocumentoPage extends ConsumerWidget {
  DocumentoPage.garanzia(String garanzia, this.id, {super.key})
    : _tutti = ((ref) => ref
          .watch(garanziaProvider(garanzia))
          .whenData((g) => g?.documenti.map((d) => (d.id, d.tipo, d.nome)) ?? const <(String, String, String)>[])),
      _rileggi = ((ref) => ref.read(garanzieProvider).rileggi()),
      _torna = ('/garanzie/$garanzia', 'Torna alla garanzia');

  DocumentoPage.spesa(AnnoMese mese, String spesa, this.id, {super.key})
    : _tutti = ((ref) =>
          ref.watch(documentiSpesaProvider(spesa)).whenData((tutti) => tutti.map((d) => (d.id, d.tipo, d.nome)))),
      _rileggi = ((ref) => ref.invalidate(documentiSpesaProvider(spesa))),
      _torna = ('/spesa/$mese/$spesa', 'Torna alla spesa');

  DocumentoPage.scontrino(String scontrino, this.id, {super.key})
    : _tutti = ((ref) =>
          ref.watch(scontrinoProvider(scontrino)).whenData((s) => s.documenti.map((d) => (d.id, d.tipo, d.nome)))),
      _rileggi = ((ref) => ref.invalidate(scontrinoProvider(scontrino))),
      _torna = ('/scontrino/$scontrino/spesa', 'Torna alla spesa');

  final String id;
  final AsyncValue<_Tutti> Function(WidgetRef ref) _tutti;
  final void Function(WidgetRef ref) _rileggi;

  /// Dove porta la crocetta se la pagina si è aperta da sola, e come lo si dice.
  final (String, String) _torna;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tutti = _tutti(ref), d = tutti.value?.where((d) => d.$1 == id).firstOrNull;
    void indietro() => esci(context, _torna.$1);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): indietro},
      child: FocusScope(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: d != null
                      ? VistaFoto([FotoScontrino(d.$1, d.$2)], nome: d.$3.replaceFirst(RegExp(r'\.\w{2,4}$'), ''))
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: tutti.isLoading
                                ? DopoUnAttimo(
                                    child: Text('Prendo il documento…', style: Stile.testo(14, colore: Sistem.medio)),
                                  )
                                : Messaggio(
                                    titolo: tutti.hasError ? 'Il documento non arriva' : "Questo documento non c'è più",
                                    testo: tutti.hasError ? fraseErrore(tutti.error) : 'È stato tolto.',
                                    azione: tutti.hasError ? 'Riprova' : _torna.$2,
                                    onAzione: tutti.hasError ? () => _rileggi(ref) : indietro,
                                  ),
                          ),
                        ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Sistem.fondo.withValues(alpha: .7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: PulsanteIcona(Icone.chiudi, etichetta: 'Chiudi', lato: 22, onTap: indietro),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
