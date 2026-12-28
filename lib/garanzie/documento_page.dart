import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../scontrini/foto_page.dart';
import '../scontrini/scontrino.dart';
import '../spese/cornice.dart';
import 'garanzie.dart';

/// Un documento di una garanzia: la foto a tutto schermo, da ingrandire; un PDF si apre fuori da qui.
class DocumentoPage extends ConsumerWidget {
  const DocumentoPage({super.key, required this.garanzia, required this.id});

  final String garanzia, id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vista = ref.watch(garanziaProvider(garanzia));
    final d = vista.value?.documenti.where((d) => d.id == id).firstOrNull;
    void indietro() => esci(context, '/garanzie/$garanzia');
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
                      ? VistaFoto([FotoScontrino(d.id, d.tipo)], nome: d.nome.replaceFirst(RegExp(r'\.\w{2,4}$'), ''))
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: vista.isLoading
                                ? DopoUnAttimo(
                                    child: Text('Prendo il documento…', style: Stile.testo(14, colore: Sistem.medio)),
                                  )
                                : Messaggio(
                                    titolo: vista.hasError ? 'Il documento non arriva' : "Questo documento non c'è più",
                                    testo: vista.hasError ? fraseErrore(vista.error) : 'È stato tolto.',
                                    azione: vista.hasError ? 'Riprova' : 'Torna alla garanzia',
                                    onAzione: vista.hasError ? ref.read(garanzieProvider).rileggi : indietro,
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
