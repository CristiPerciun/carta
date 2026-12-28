// I riquadri della pagina Mese: quanto si è speso, le due vie per aggiungere una spesa, il progetto in corso.
import 'dart:math';

import 'package:flutter/material.dart';

import '../comune/euro.dart';
import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../progetti/progetto.dart';
import '../spese/coda_sheet.dart';
import 'mese.dart';

/// Il fondo pieno dei riquadri, senza bordo.
class Riquadro extends StatelessWidget {
  const Riquadro({super.key, required this.child, this.margini = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsets margini;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: Sistem.riquadro, borderRadius: BorderRadius.circular(Sistem.raggio)),
    child: Padding(padding: margini, child: child),
  );
}

// ---------------------------------------------------------------------- lo speso

class RiquadroSpeso extends StatelessWidget {
  const RiquadroSpeso(this.vista, {super.key, required this.oggi});

  final VistaMese vista;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => Stack(
      children: [
        Riquadro(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Speso finora', style: Stile.nome(14)),
              SuUnaRiga(euro(vista.totale, simbolo: true), stile: Stile.numeri(34, alto: 1.25)),
              Text(fraseConfronto(vista), style: Stile.testo(13, colore: Sistem.medio)),
              DatiVecchi(vista, oggi: oggi),
              if (vista.fette.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Barra(vista.fette),
                const SizedBox(height: 12),
                _Legenda(vista.fette),
              ],
            ],
          ),
        ),
        // Nello spazio libero accanto al titolo: quando arriva o se ne va non sposta niente
        Positioned(
          top: 5,
          right: 16,
          child: PillolaCoda(corta: c.maxWidth < MediaQuery.textScalerOf(context).scale(178) + 86),
        ),
      ],
    ),
  );
}

/// Lo speso di un mese nel suo elenco, con tutte le categorie: toccandone una restano solo le sue spese.
class RiquadroCategorie extends StatelessWidget {
  const RiquadroCategorie(
    this.vista, {
    super.key,
    required this.mese,
    required this.fette,
    required this.oggi,
    required this.scelta,
    required this.onScelta,
  });

  /// Null: ancora non si sa. Il posto resta, così quando arriva il totale non si sposta.
  final VistaMese? vista;
  final AnnoMese mese;
  final List<Fetta> fette;
  final DateTime oggi;

  /// L'id della categoria che si sta guardando, o null.
  final String? scelta;
  final ValueChanged<String?> onScelta;

  @override
  Widget build(BuildContext context) {
    final v = vista;
    return Riquadro(
      margini: const EdgeInsets.fromLTRB(8, 16, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(mese.contiene(oggi) ? 'Speso finora' : 'Speso ${mese.aNome}', style: Stile.nome(14)),
                SuUnaRiga(v == null ? '€\u00A0—' : euro(v.totale, simbolo: true), stile: Stile.numeri(34, alto: 1.25)),
                if (v != null && v.confronto != null)
                  Text(fraseConfronto(v), style: Stile.testo(13, colore: Sistem.medio)),
                if (v != null) DatiVecchi(v, oggi: oggi),
              ],
            ),
          ),
          FaPosto(
            child: fette.isEmpty
                ? const SizedBox(width: double.infinity)
                : Column(
                    children: [
                      Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 6), child: _Barra(fette)),
                      _Legenda(fette, scelta: scelta, onScelta: onScelta),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// «311,45 in più di dicembre, allo stesso giorno». Se il mese prima non ha spese, quante sono queste.
String fraseConfronto(VistaMese v) {
  final differenza = v.confronto;
  if (differenza == null) {
    return v.spese.isEmpty ? 'Nessuna spesa ${v.mese.aNome}' : quanteSpese(v.spese.length);
  }
  final prima = '${v.mese.prima.nome}${v.stessoGiorno ? ', allo stesso giorno' : ''}';
  if (differenza == 0) return 'Uguale a $prima';
  return '${euro(differenza.abs())} in ${differenza > 0 ? 'più' : 'meno'} di $prima';
}

/// Di quando sono i dati, se adesso il server non risponde. Altrimenti niente.
class DatiVecchi extends StatelessWidget {
  const DatiVecchi(this.vista, {super.key, required this.oggi});

  final VistaMese vista;
  final DateTime oggi;

  @override
  Widget build(BuildContext context) {
    final aggiornata = vista.aggiornata;
    final frase = aggiornata == null
        ? 'per ora vedi solo le spese scritte qui' // il mese è cominciato senza rete
        : 'dati ${diQuando(aggiornata, oggi)}';
    // Arriva quando la pagina è già sullo schermo: il resto le fa posto, non salta
    return FaPosto(
      child: SizedBox(
        width: double.infinity,
        child: vista.vecchia
            ? Text('Il Raspberry non risponde: $frase', style: Stile.testo(13, colore: Sistem.medio))
            : null,
      ),
    );
  }
}

/// Quanto pesa ogni categoria: una fetta per una, in proporzione.
class _Barra extends StatelessWidget {
  const _Barra(this.fette);

  static const _spazio = 3.0, _minima = 4.0;

  final List<Fetta> fette;

  @override
  Widget build(BuildContext context) {
    final totale = fette.fold(0, (somma, f) => somma + f.importo);
    return Semantics(
      container: true,
      image: true,
      label: [for (final f in fette) '${f.nome} ${(f.importo * 100 / totale).round()} per cento'].join(', '),
      child: SizedBox(
        height: 10,
        child: LayoutBuilder(
          builder: (context, c) {
            final posto = c.maxWidth - _spazio * (fette.length - 1);
            // Una fetta da pochi centesimi si vede lo stesso: la larghezza che le manca la cede la più grande
            final larghe = [for (final f in fette) max(_minima, posto * f.importo / totale)];
            final grande = larghe.indexOf(larghe.reduce(max));
            larghe[grande] -= larghe.fold(0.0, (somma, l) => somma + l) - posto;
            return Row(
              children: [
                for (final (i, f) in fette.indexed) ...[
                  if (i > 0) const SizedBox(width: _spazio),
                  SizedBox(width: larghe[i], height: 10, child: _Macchia(f.colore, raggio: 3)),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Macchia extends StatelessWidget {
  const _Macchia(this.colore, {required this.raggio});

  final int colore;
  final double raggio;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: coloreCategoria(colore), borderRadius: BorderRadius.circular(raggio)),
  );
}

/// Su due colonne, su una se le scritte non ci stanno.
class _Legenda extends StatelessWidget {
  const _Legenda(this.fette, {this.scelta, this.onScelta});

  final List<Fetta> fette;

  /// Se c'è [onScelta] ogni voce si tocca, e ritoccando quella [scelta] si torna a tutte.
  final String? scelta;
  final ValueChanged<String?>? onScelta;

  @override
  Widget build(BuildContext context) {
    final voci = [
      for (final f in fette)
        _daToccare(
          f,
          Row(
            children: [
              SizedBox.square(dimension: 8, child: _Macchia(f.colore, raggio: 2)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(f.nome, style: Stile.testo(13), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              Text(euroTondi(f.importo), style: Stile.numeri(13)),
            ],
          ),
        ),
    ];
    // Quelle che si toccano hanno già il loro spazio intorno
    final fitte = onScelta != null;
    return LayoutBuilder(
      builder: (context, c) {
        final colonne = c.maxWidth < MediaQuery.textScalerOf(context).scale(290) ? 1 : 2;
        return Column(
          children: [
            for (var i = 0; i < voci.length; i += colonne) ...[
              if (i > 0 && !fitte) const SizedBox(height: 6),
              Row(
                children: [
                  for (var j = 0; j < colonne; j++) ...[
                    if (j > 0 && !fitte) const SizedBox(width: 16),
                    Expanded(child: i + j < voci.length ? voci[i + j] : const SizedBox()),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  /// Nome e cifra si leggono insieme: se la voce si tocca li unisce già [Premibile].
  Widget _daToccare(Fetta f, Widget voce) => onScelta == null
      ? MergeSemantics(child: voce)
      : Premibile(
          onTap: () => onScelta!(f.categoria == scelta ? null : f.categoria),
          selezionato: f.categoria == scelta,
          fondo: f.categoria == scelta ? Sistem.n600 : Colors.transparent,
          raggio: 6,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: voce),
          ),
        );
}

// ---------------------------------------------------------------------- Scatta e Scrivi

/// Una tessera con l'icona sopra e la parola sotto.
class Tessera extends StatelessWidget {
  const Tessera(this.icona, this.scritta, {super.key, required this.onTap, this.primaria = false});

  final Icone icona;
  final String scritta;
  final VoidCallback onTap;
  final bool primaria;

  @override
  Widget build(BuildContext context) {
    final colore = primaria ? Sistem.suAzione : Sistem.forte;
    return Premibile(
      onTap: onTap,
      fondo: primaria ? Sistem.azione : Sistem.riquadro,
      fondoSopra: primaria ? Sistem.azioneSopra : null,
      fondoPremuto: primaria ? Sistem.azionePremuta : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 76),
        padding: const EdgeInsets.all(8),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icona(icona, lato: 24, colore: colore),
            const SizedBox(height: 6),
            Text(scritta, style: Stile.nome(13, colore: colore)),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------- il progetto

/// Tra quelli in corso, quello con la spesa più recente; se nessuno ne ha, l'ultimo toccato.
Progetto? progettoInCorso(List<Progetto> progetti) {
  final inCorso = progetti.where((p) => p.stato == StatoProgetto.inCorso).toList()
    ..sort((a, b) {
      final (ua, ub) = (a.ultima, b.ultima);
      final perData = ua == null || ub == null ? (ua == ub ? 0 : (ua == null ? 1 : -1)) : ub.compareTo(ua);
      return perData != 0 ? perData : b.modificato.compareTo(a.modificato);
    });
  return inCorso.firstOrNull;
}

class RiquadroProgetto extends StatelessWidget {
  const RiquadroProgetto(this.progetti, {super.key, required this.onTap});

  /// Null: ancora non si sa quali sono.
  final List<Progetto>? progetti;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = progettoInCorso(progetti ?? const []);
    return Premibile(
      onTap: onTap,
      fondo: Sistem.riquadro,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p?.nome ?? 'Progetti', style: Stile.nome(14), maxLines: 2, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  p != null
                      ? fraseResta(p)
                      : progetti == null
                      ? ''
                      : 'Nessuno in corso',
                  style: Stile.testo(13, colore: Sistem.medio),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (p == null)
              const Icona(Icone.martello, lato: 24, colore: Sistem.medio)
            else if (p.budget == null)
              _Numeri(sopra: euro(p.speso), sotto: p.spese == 0 ? 'nessuna spesa' : quanteSpese(p.spese))
            else
              _Numeri(
                sopra: '${(p.parte! * 100).round()}%',
                sotto: '${euro(p.speso)} di ${p.budget! % 100 == 0 ? euroTondi(p.budget!) : euro(p.budget!)}',
                parte: p.parte,
              ),
          ],
        ),
      ),
    );
  }
}

/// «restano € 3.107,40», «€ 120,00 oltre il budget», «senza budget»
String fraseResta(Progetto p) => switch (p.resta) {
  null => 'senza budget',
  0 => 'budget finito',
  final r when r < 0 => '${euro(-r, simbolo: true)} oltre il budget',
  final r => 'restano ${euro(r, simbolo: true)}',
};

class _Numeri extends StatelessWidget {
  const _Numeri({required this.sopra, required this.sotto, this.parte});

  final String sopra, sotto;

  /// Quanta parte del budget è andata; null se non ce n'è uno.
  final double? parte;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SuUnaRiga(sopra, stile: Stile.numeri(28)),
      if (parte != null) ...[
        const SizedBox(height: 2),
        Container(
          height: 6,
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(color: Sistem.n600, borderRadius: BorderRadius.circular(3)),
          child: FractionallySizedBox(
            widthFactor: parte!.clamp(0, 1).toDouble(),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: parte! > 1 ? Sistem.ruggine : Sistem.muschio,
                borderRadius: BorderRadius.circular(3),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ],
      const SizedBox(height: 6),
      Text(sotto, style: Stile.numeri(12, colore: Sistem.medio)),
    ],
  );
}
