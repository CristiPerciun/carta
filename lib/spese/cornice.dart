// Quello che «Nuova spesa» e «Correggi la spesa» hanno uguale: la cornice, le righe, e la domanda prima di uscire.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../accesso/sessione.dart';
import '../comune/euro.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../progetti/progetto.dart';
import 'avvio.dart';
import 'bozza.dart';
import 'fogli.dart';
import 'frase.dart';
import 'spesa.dart';

/// Vero sul computer: lì Invio salva. Sul telefono il tasto «fine» chiude solo la tastiera, così si vedono tutte le
/// righe prima di salvare.
bool get invioSalva => switch (defaultTargetPlatform) {
  TargetPlatform.iOS || TargetPlatform.android => false,
  _ => true,
};

/// Il titolo con la crocetta, il contenuto che scorre, e in fondo la frase e i pulsanti. Con la tastiera aperta il
/// fondo le sta sopra.
class Cornice extends StatefulWidget {
  const Cornice({
    super.key,
    required this.titolo,
    required this.corpo,
    this.messaggio = '',
    this.allarme = false,
    this.azioni,
    this.onSalva,
  });

  final String titolo;
  final Widget corpo;

  /// La frase sopra i pulsanti; [allarme] se dice che qualcosa non è andato.
  final String messaggio;
  final bool allarme;
  final Widget? azioni;
  final VoidCallback? onSalva;

  @override
  State<Cornice> createState() => _CorniceState();
}

class _CorniceState extends State<Cornice> {
  @override
  void initState() {
    super.initState();
    senzaFrasi(context);
  }

  @override
  Widget build(BuildContext context) {
    final Cornice(:titolo, :corpo, :messaggio, :allarme, :azioni, :onSalva) = widget;
    final salva = invioSalva ? onSalva : null;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => esci(context),
        const SingleActivator(LogicalKeyboardKey.enter): ?salva,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): ?salva,
      },
      // Tiene il fuoco dentro la pagina: Esc e Invio valgono anche quando non è scelto niente
      child: FocusScope(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Colonna(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(header: true, child: Text(titolo, style: Stile.titolo(22))),
                        ),
                        PulsanteIcona(Icone.chiudi, etichetta: 'Chiudi', lato: 22, onTap: () => esci(context)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      primary: true,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: corpo,
                    ),
                  ),
                  if (azioni != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            liveRegion: true,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 20),
                              child: Text(
                                messaggio,
                                textAlign: TextAlign.center,
                                style: Stile.testo(13, colore: allarme ? Sistem.forte : Sistem.tenue),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          azioni,
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// «Bar, € 3,20»
String nomeEImporto(Spesa s) => '${s.descrizione}, ${euro(s.importo, simbolo: true)}';

// ---------------------------------------------------------------------- uscire

/// Da dove si era venuti; al mese se la pagina è stata aperta da sola.
void esci(BuildContext context, [String altrimenti = '/']) => context.canPop() ? context.pop() : context.go(altrimenti);

/// Chiamata prima di lasciare la pagina, comunque succeda: la crocetta, Esc, «indietro» del browser o del telefono.
/// Vero se si può andare: quello che è scritto non si perde mai senza chiederlo.
Future<bool> lasciaBozza(BuildContext context) async {
  final app = ProviderScope.containerOf(context, listen: false);
  final bozza = app.read(bozzaProvider), notifier = app.read(bozzaProvider.notifier);
  // Se è l'accesso a essere scaduto non si chiede niente: la bozza resta, e si ritrova dopo essere rientrati
  if (bozza.piena && app.read(sessioneProvider).value != null) {
    if (notifier.inDomanda) return false;
    notifier.inDomanda = true;
    final nuova = bozza.spesa == null;
    final via = await chiedi(
      context,
      domanda: nuova ? 'Butti via quello che hai scritto?' : 'Lasci perdere le correzioni?',
      spiegazione: nuova ? 'La spesa non è ancora salvata.' : "La spesa resta com'era.",
      si: nuova ? 'Butta via' : 'Lascia perdere',
      no: nuova ? 'Continua a scrivere' : 'Continua a correggere',
    );
    notifier.inDomanda = false;
    if (!via) return false;
    notifier.svuota();
  }
  // Nella storia del browser la pagina lascia il posto a quella dopo: con «indietro» non si riapre, vuota
  if (context.mounted) Router.neglect(context, () {});
  return true;
}

// ---------------------------------------------------------------------- le righe

/// Quello che si è capito, una riga per cosa. Ogni riga si tocca e si corregge.
class RigheSpesa extends ConsumerWidget {
  const RigheSpesa(this.valori, {super.key, this.detrazione, this.nota, required this.onCorretta});

  final FraseLetta valori;

  /// Se va in detrazione. Null: non se ne parla, e la riga non c'è.
  final bool? detrazione;

  /// Vuota se non ce n'è una. Null: non se ne parla.
  final String? nota;
  final ValueChanged<Correzioni> onCorretta;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final oggi = ref.watch(oggiProvider);
    final avvio = ref.watch(avvioProvider).value ?? const Avvio();
    final v = valori;
    // Un rimborso resta un rimborso: si corregge quanto, non il segno
    final segno = (v.importo ?? 0) < 0 ? -1 : 1;

    Future<void> correggi<T>(Future<T?> domanda, Correzioni Function(T risposta) come) async {
      final risposta = await domanda;
      if (risposta != null && context.mounted) onCorretta(come(risposta));
    }

    return Scheda(
      righe: [
        _Riga(
          'Importo',
          v.importo == null ? '—' : euro(v.importo!, simbolo: true),
          icona: Icone.matita,
          alto: 64,
          stile: Stile.numeri(26),
          intero: true,
          onTap: () => correggi(chiediImporto(context, v.importo), (c) => Correzioni(importo: segno * c)),
        ),
        _Riga(
          'Dove o cosa',
          v.descrizione.isEmpty ? '—' : v.descrizione,
          icona: Icone.matita,
          stile: Stile.nome(14),
          onTap: () => correggi(chiediDescrizione(context, v.descrizione), (testo) => Correzioni(descrizione: testo)),
        ),
        _Riga(
          'Quando',
          giornoIntero(v.data, oggi),
          icona: Icone.calendario,
          onTap: () => correggi(chiediGiorno(context, v.data, oggi), (giorno) => Correzioni(data: giorno)),
        ),
        _Riga(
          'Categoria',
          avvio.categoria(v.categoria)?.nome ?? 'Da scegliere',
          onTap: () => correggi(
            scegli<String?>(
              context,
              titolo: 'Categoria',
              attuale: v.categoria,
              voci: [
                for (final c in avvio.categorie)
                  (valore: c.id, nome: c.nome, nota: null, segno: Icona(Icone.diCategoria(c.icona))),
              ],
            ),
            (scelta) => Correzioni(categoria: scelta.$1),
          ),
        ),
        _Riga(
          'Progetto',
          avvio.progetto(v.progetto)?.nome ?? 'Nessuno',
          onTap: () => correggi(
            scegli<String?>(
              context,
              titolo: 'Progetto',
              attuale: v.progetto,
              voci: [
                (valore: null, nome: 'Nessuno', nota: null, segno: null),
                for (final stato in const [StatoProgetto.inCorso, StatoProgetto.daFare, StatoProgetto.finito])
                  for (final p in avvio.progetti.where((p) => p.stato == stato))
                    (valore: p.id, nome: p.nome, nota: stato == StatoProgetto.inCorso ? null : stato.nome, segno: null),
              ],
            ),
            (scelta) => Correzioni(progetto: scelta),
          ),
        ),
        _Riga(
          'Pagato con',
          v.pagamento.nome,
          onTap: () => correggi(
            scegli<Pagamento>(
              context,
              titolo: 'Pagato con',
              attuale: v.pagamento,
              voci: [for (final p in Pagamento.values) (valore: p, nome: p.nome, nota: null, segno: null)],
            ),
            (scelta) => Correzioni(pagamento: scelta.$1),
          ),
        ),
        _Riga(
          'È una spesa',
          v.ambito.nome,
          onTap: () => onCorretta(Correzioni(ambito: v.ambito == Ambito.casa ? Ambito.personale : Ambito.casa)),
        ),
        if (detrazione case final si?)
          _Riga(
            'In detrazione',
            // Dieci rate, e poi cinque anni in cui il fisco può chiederla: la foto non sostituisce la carta
            si ? 'Sì, tieni la carta fino a fine ${v.data.year + 15}' : 'No',
            onTap: () => onCorretta(Correzioni(detrazione: !si)),
          ),
        if (nota case final nota?)
          _Riga(
            'Nota',
            nota.isEmpty ? 'Nessuna' : nota,
            icona: Icone.matita,
            daLeggere: nota.isNotEmpty,
            onTap: () => correggi(chiediNota(context, nota), (testo) => Correzioni(nota: testo)),
          ),
      ],
    );
  }
}

class _Riga extends StatelessWidget {
  const _Riga(
    this.nome,
    this.valore, {
    required this.onTap,
    this.icona = Icone.scegli,
    this.alto = 50,
    this.stile,
    this.intero = false,
    this.daLeggere = false,
  });

  final String nome, valore;
  final VoidCallback onTap;
  final Icone icona;
  final double alto;
  final TextStyle? stile;

  /// Su una riga sola, anche a costo di rimpicciolirsi.
  final bool intero;

  /// Un testo lungo: tutto, e dall'inizio della riga come lo si legge.
  final bool daLeggere;

  @override
  Widget build(BuildContext context) {
    final aspetto = stile ?? Stile.testo(14);
    return Premibile(
      onTap: onTap,
      raggio: 0,
      anelloDentro: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: alto),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: daLeggere ? 14 : 6),
          child: Row(
            crossAxisAlignment: daLeggere ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              Text(nome, style: Stile.testo(14, colore: Sistem.tenue)),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: daLeggere ? Alignment.centerLeft : Alignment.centerRight,
                  heightFactor: 1,
                  child: intero
                      ? SuUnaRiga(valore, stile: aspetto)
                      : daLeggere
                      ? Text(valore, style: aspetto)
                      : Text(
                          valore,
                          textAlign: TextAlign.end,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: aspetto,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Icona(icona, lato: 16),
            ],
          ),
        ),
      ),
    );
  }
}
