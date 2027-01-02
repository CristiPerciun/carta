// Le due scadenze di quello che si è comprato, che sono due cose diverse: fino a quando lo si può rendere, se ci si ripensa, e
// fino a quando è in garanzia, se ha un difetto. In grande c'è quella che conta adesso, sotto l'altra.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../garanzie/garanzia.dart';
import '../garanzie/pezzi.dart';
import '../mese/riquadri.dart';
import '../ricorrenti/frasi.dart' show alDi;
import 'parti_scontrino.dart';
import 'scontrino.dart';

/// Dove si scrive una garanzia nata da uno scontrino.
String nuovaGaranzia(String scontrino) =>
    Uri(path: '/garanzie/nuova', queryParameters: {'scontrino': scontrino}).toString();

class Scadenze extends StatelessWidget {
  const Scadenze(
    this.scontrino, {
    super.key,
    required this.oggi,
    required this.garanzie,
    required this.rendendo,
    required this.onCassa,
    required this.onRendo,
    required this.onRicorda,
  });

  final Scontrino scontrino;
  final DateTime oggi;

  /// Quelle già tenute da questo scontrino. Null se è di roba che si consuma: allora di garanzia non si parla.
  final List<Garanzia>? garanzie;

  /// Vero mentre si scelgono gli articoli resi.
  final bool rendendo;
  final VoidCallback onCassa;
  final VoidCallback? onRendo;
  final ValueChanged<bool>? onRicorda;

  @override
  Widget build(BuildContext context) {
    final s = scontrino, entro = s.resoEntro, giorni = entro == null ? null : giorniTra(oggi, entro);
    final aperto = giorni != null && giorni >= 0;
    final tuttoReso = s.netto <= 0 || s.articoli.isNotEmpty && s.articoli.every((a) => a.restano == 0);
    final fine = tuttoReso || rendendo ? null : _finoAl();
    final reso = !aperto && fine != null
        ? _inGaranzia(context, fine)
        : _daRendere(entro: entro, giorni: giorni, tuttoReso: tuttoReso);
    return Riquadro(
      margini: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          reso,
          if (fine != null) ...[
            const SizedBox(height: 1, child: ColoredBox(color: Sistem.bordoForte)),
            aperto ? _poiLaGaranzia(context, fine) : _ilResoEFinito(entro),
          ],
        ],
      ),
    );
  }

  /// Fino a quando è in garanzia: la prima che finisce tra quelle tenute, o i due anni di legge. Null se non lo è più.
  DateTime? _finoAl() {
    final tenute = garanzie;
    if (tenute == null) return null;
    final date = tenute.isEmpty ? [?scontrino.legge] : [for (final g in tenute) g.finoAl];
    final valide = [
      for (final d in date)
        if (!d.isBefore(oggi)) d,
    ];
    return valide.isEmpty ? null : valide.reduce((a, b) => b.isBefore(a) ? b : a);
  }

  // ------------------------------------------------------------------ il reso

  Widget _daRendere({required DateTime? entro, required int? giorni, required bool tuttoReso}) {
    final s = scontrino, aperto = giorni != null && giorni >= 0 && !tuttoReso;
    final (String sopra, String? grande) = tuttoReso
        ? ('Hai reso tutto', null)
        : giorni == null
        ? ('Nessun limite segnato per il reso', null)
        : giorni < 0
        ? ('Il reso era possibile fino ${alGiorno(entro!, oggi)}', null)
        : switch (staccaGiorno(alGiorno(entro!, oggi))) {
            (final prima, final giorno) => ('Puoi rendere ${s.resi.isEmpty ? '' : 'il resto '}fino $prima', giorno),
          };
    final lascia = aperto && !rendendo;
    return Padding(
      // La riga da toccare ha già il suo spazio
      padding: EdgeInsets.fromLTRB(16, 16, 16, lascia ? 2 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          grande == null
              ? Text(sopra, style: Stile.nome(14))
              : QuantoResta(sopra, grande, resta: giorni == 0 ? null : (giorni == 1 ? '1 giorno' : '$giorni giorni')),
          if (lascia) ...[
            const SizedBox(height: 14),
            Text(_seCiHaiRipensato(), style: Stile.testo(14, colore: Sistem.medio)),
          ],
          const SizedBox(height: 14),
          if (tuttoReso && !rendendo)
            Pulsante('Mostra alla cassa', primario: false, onTap: onCassa)
          else
            DuePulsanti(
              Pulsante('Mostra alla cassa', stretto: true, onTap: onCassa),
              Pulsante(rendendo ? 'Annulla' : 'Ho reso qualcosa', stretto: true, primario: false, onTap: onRendo),
            ),
          if (lascia)
            Center(
              child: Premibile(
                onTap: onRicorda == null ? null : () => onRicorda!(s.resoChiuso),
                raggio: 6,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  child: Text.rich(
                    TextSpan(
                      text: s.resoChiuso ? 'Non te lo ricordo più. ' : null,
                      children: [
                        TextSpan(text: s.resoChiuso ? 'Ricordamelo' : 'Lascia stare', style: _sottolineato),
                        if (!s.resoChiuso) const TextSpan(text: ', non ricordarmelo'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: Stile.testo(13, colore: Sistem.medio),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static const _sottolineato = TextStyle(
    color: Sistem.forte,
    decoration: TextDecoration.underline,
    decorationColor: Sistem.bordoForte,
  );

  /// Le regole del negozio, se i giorni sono i suoi. Se li ha cambiati chi l'ha controllato, le sue parole non valgono più.
  String _seCiHaiRipensato() {
    final t = scontrino.termine;
    return t != null && t.giorni == scontrino.giorniReso
        ? 'Se ci hai ripensato: ${t.frase}'
        : 'Se ci hai ripensato, e funziona. Porta lo scontrino.';
  }

  /// Sotto la garanzia: il reso non c'è più, o non c'è mai stato. Qualche negozio lo accetta lo stesso: si può segnare.
  Widget _ilResoEFinito(DateTime? entro) {
    final t = scontrino.termine;
    return _Altra(
      Icone.reso,
      entro == null ? 'Nessun limite segnato per il reso' : 'Il reso è finito ${ilGiornoEMese(entro, oggi)}',
      entro != null
          ? 'Se funziona, non si può più ridare indietro.'
          : t != null && t.giorni == null
          ? t.frase
          : 'Se ci hai ripensato, chiedi al negozio.',
      azione: 'Ho reso qualcosa lo stesso',
      onTap: onRendo,
    );
  }

  // ------------------------------------------------------------------ la garanzia

  void _apriGaranzia(BuildContext context) => context.push(switch (garanzie!) {
    [] => nuovaGaranzia(scontrino.id),
    [final una] => '/garanzie/${una.id}',
    _ => '/garanzie/${garanzie!.reduce((a, b) => b.finoAl.isBefore(a.finoAl) ? b : a).id}',
  });

  Widget _inGaranzia(BuildContext context, DateTime fine) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuantoResta.finoAl(fine, oggi),
        const SizedBox(height: 14),
        Text(_soloSeHaUnDifetto(), style: Stile.testo(14, colore: Sistem.medio)),
        const SizedBox(height: 14),
        DuePulsanti(
          Pulsante('Mostra scontrino', stretto: true, onTap: onCassa),
          Pulsante(
            garanzie!.isEmpty ? 'Tieni la garanzia' : 'Apri la garanzia',
            stretto: true,
            primario: false,
            onTap: () => _apriGaranzia(context),
          ),
        ),
      ],
    ),
  );

  String _soloSeHaUnDifetto() {
    final negozio = scontrino.nome ?? 'il negozio';
    final tenute = [
      for (final g in garanzie!)
        if (!g.finita(oggi)) g,
    ];
    if (tenute.isEmpty) return 'Solo se ha un difetto: sono i due anni di legge, e risponde $negozio, non la marca.';
    final g = tenute.reduce((a, b) => b.finoAl.isBefore(a.finoAl) ? b : a);
    final chi = g.legge.isBefore(oggi) ? 'adesso risponde la marca' : 'risponde $negozio, non la marca';
    return '${_diQuale(g, tenute.length)}Solo se ha un difetto: $chi.';
  }

  /// Con più articoli va detto di quale si parla: gli altri hanno i soli due anni di legge.
  String _diQuale(Garanzia g, int tenute) => tenute > 1
      ? '${g.nome}, la prima che finisce. '
      : scontrino.articoli.length > 1
      ? '${g.nome}. '
      : '';

  /// Sotto il reso ancora aperto.
  Widget _poiLaGaranzia(BuildContext context, DateTime fine) {
    final sua = garanzie!.where((g) => g.finoAl == fine).firstOrNull;
    return _Altra(
      Icone.scudo,
      "Poi c'è la garanzia",
      '${sua == null ? '' : _diQuale(sua, garanzie!.length)}Solo se ha un difetto, fino ${alDi(fine, oggi)}',
      dopo: const Icona(Icone.avanti, lato: 18),
      onTap: () => _apriGaranzia(context),
    );
  }
}

/// La scadenza che adesso conta meno. Si tocca tutta.
class _Altra extends StatelessWidget {
  const _Altra(this.icona, this.sopra, this.sotto, {this.azione, this.dopo, required this.onTap});

  final Icone icona;
  final String sopra, sotto;

  /// Che cosa succede toccandola, se non apre una pagina.
  final String? azione;
  final Widget? dopo;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    anelloDentro: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: 62),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: azione == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
        children: [
          Icona(icona, lato: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(sopra, style: Stile.nome(14)),
                Text(sotto, style: Stile.testo(13, colore: Sistem.medio)),
                if (azione != null) ...[const SizedBox(height: 4), Sottolineata(azione!)],
              ],
            ),
          ),
          if (dopo != null) ...[const SizedBox(width: 12), dopo!],
        ],
      ),
    ),
  );
}
