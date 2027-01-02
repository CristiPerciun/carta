import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/euro.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/cornice.dart';
import '../spese/spesa.dart';
import 'parti_scontrino.dart';
import 'schermo.dart';
import 'scontrino.dart';
import 'scontrino_aperto.dart';

/// I dati con cui la cassa ritrova lo scontrino, chiari e grandi: si leggono con il telefono in mano a un altro. È la sola
/// pagina chiara dell'app, e finché è aperta lo schermo non si spegne.
class SchedaPage extends ConsumerStatefulWidget {
  const SchedaPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<SchedaPage> createState() => _SchedaPageState();
}

class _SchedaPageState extends ConsumerState<SchedaPage> {
  late final _schermo = ref.read(schermoAccesoProvider);

  @override
  void initState() {
    super.initState();
    _schermo(true);
  }

  @override
  void dispose() {
    _schermo(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final letto = ref.watch(scontrinoProvider(widget.id)), s = letto.daMostrare;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => esci(context)},
      child: FocusScope(
        autofocus: true,
        child: IconTheme(
          data: const IconThemeData(color: Sistem.n800),
          child: Scaffold(
            backgroundColor: Sistem.n000,
            body: SafeArea(
              child: Colonna(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 12, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                s?.nome ?? 'Scontrino',
                                style: Stile.titolo(22).copyWith(color: Sistem.n900),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          PulsanteIcona(Icone.chiudi, etichetta: 'Chiudi', lato: 22, onTap: () => esci(context)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        primary: true,
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: s == null ? _assente(letto) : _Dati(s),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 26),
                      child: s == null || s.foto.isEmpty
                          ? _Pulsante('Fatto', onTap: () => esci(context))
                          : DuePulsanti(
                              _Pulsante(
                                'Mostra la foto',
                                primario: false,
                                onTap: () => context.push('/scontrino/${widget.id}/foto'),
                              ),
                              _Pulsante('Fatto', onTap: () => esci(context)),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _assente(AsyncValue<Scontrino> letto) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        letto.hasError ? fraseErrore(letto.error) : 'Prendo i dati…',
        style: Stile.testo(16, colore: Sistem.n800, alto: 1.45),
      ),
      if (letto.hasError) ...[
        const SizedBox(height: 16),
        _Pulsante('Riprova', primario: false, onTap: () => ref.invalidate(scontrinoProvider(widget.id))),
      ],
    ],
  );
}

class _Dati extends StatelessWidget {
  const _Dati(this.scontrino);

  final Scontrino scontrino;

  @override
  Widget build(BuildContext context) {
    final s = scontrino, data = s.data;
    String due(int n) => n.toString().padLeft(2, '0');
    // «0412-0087» è la chiusura della cassa e il numero dello scontrino in quel giorno: alla cassa li chiedono così
    final parti = RegExp(r'^0*(\d+)[-/ ]0*(\d+)$').firstMatch(s.numero ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
            s.barre == null
                ? 'Con questi dati la cassa ritrova lo scontrino.'
                : 'Fai leggere questo codice, o detta i numeri.',
            style: Stile.testo(16, colore: Sistem.n800, alto: 1.45),
          ),
        ),
        if (s.barre case final barre?) ...[CodiceABarre(barre), const SizedBox(height: 16)],
        _Riga(filo: const BorderSide(color: Sistem.n900, width: 2), [
          _Dato(
            'Documento n.',
            s.numero,
            misura: 50,
            alto: 1.15,
            manca: 'non letto',
            sotto: parti == null ? null : 'chiusura ${parti[1]}, scontrino ${parti[2]}',
          ),
        ]),
        _Riga([_Dato('Matricola del registratore', s.matricola, misura: 32, manca: 'non letta')]),
        _Riga([
          _Dato(
            'Data e ora',
            data == null ? null : '${due(data.day)}-${due(data.month)}-${data.year}${s.ora == null ? '' : ' ${s.ora}'}',
            misura: 32,
            manca: 'non letta',
          ),
        ]),
        _Riga([
          _Dato('Totale', s.totale == null ? null : euro(s.totale!, simbolo: true), misura: 26, manca: 'non letto'),
          _Dato(
            'Aliquote IVA',
            s.iva.isEmpty ? null : {for (final v in s.iva) v.detta}.join(', '),
            misura: 26,
            manca: 'non lette',
          ),
        ]),
        // In contanti non c'è, e non è un dato che manca
        if (s.transazione != null || (s.pagamento ?? Pagamento.carta) == Pagamento.carta)
          _Riga([
            _Dato.tanti(
              'Codice di transazione',
              s.transazione?.split(RegExp(r'\s*[,;\n]\s*')) ?? const [],
              misura: 26,
              manca: 'non segnato',
            ),
          ]),
        _Riga(ultima: true, [
          _Dato('Partita IVA', s.partitaIva, misura: 18, alto: 1.5, manca: 'non letta'),
          // Chi non lo dà alla cassa non ce l'ha: non è un dato che manca
          _Dato('Codice lotteria', s.codiceLotteria ?? 'non dato', misura: 18, alto: 1.5, manca: ''),
        ]),
      ],
    );
  }
}

/// Il codice a barre stampato in fondo allo scontrino, grande quanto la pagina: la cassa lo legge dallo schermo come dalla carta.
class CodiceABarre extends StatelessWidget {
  const CodiceABarre(this.barre, {super.key});

  final InFondo barre;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Il codice a barre dello scontrino: ${barre.testo}',
    child: ExcludeSemantics(
      child: Column(
        children: [
          SizedBox(
            height: 104,
            width: double.infinity,
            child: CustomPaint(painter: _Righe(barre.moduli, punti: MediaQuery.devicePixelRatioOf(context))),
          ),
          const SizedBox(height: 6),
          SuUnaRiga(barre.testo, stile: Stile.numeri(15, colore: Sistem.n900)),
        ],
      ),
    ),
  );
}

class _Righe extends CustomPainter {
  const _Righe(this.moduli, {required this.punti});

  final String moduli;

  /// Quanti punti dello schermo fa uno dei nostri. Ogni riga ne prende un numero intero: con i bordi sfumati non si leggerebbe.
  final double punti;

  @override
  void paint(Canvas canvas, Size size) {
    final larga = max(1, (size.width * punti / moduli.length).floor()) / punti;
    final da = ((size.width - larga * moduli.length) / 2 * punti).round() / punti;
    final nero = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var i = 0; i < moduli.length; i++) {
      final inizio = i;
      while (i < moduli.length && moduli[i] == '1') {
        i++;
      }
      if (i > inizio) canvas.drawRect(Rect.fromLTWH(da + inizio * larga, 0, (i - inizio) * larga, size.height), nero);
    }
  }

  @override
  bool shouldRepaint(_Righe prima) => prima.moduli != moduli || prima.punti != punti;
}

class _Riga extends StatelessWidget {
  const _Riga(this.dati, {this.filo = const BorderSide(color: Sistem.n300), this.ultima = false});

  final List<Widget> dati;
  final BorderSide filo;
  final bool ultima;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(
      border: Border(top: filo, bottom: ultima ? filo : BorderSide.none),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, d) in dati.indexed) ...[if (i > 0) const SizedBox(width: 16), Expanded(child: d)],
      ],
    ),
  );
}

/// Un dato con il suo nome sopra. Se manca lo si dice: uno spazio vuoto sembrerebbe un errore.
class _Dato extends StatelessWidget {
  _Dato(String nome, String? valore, {required double misura, double alto = 1.3, required String manca, String? sotto})
    : this.tanti(nome, [?valore], misura: misura, alto: alto, manca: manca, sotto: sotto);

  /// Uno accanto all'altro, e a capo quando non ci stanno.
  const _Dato.tanti(this.nome, this.valori, {required this.misura, this.alto = 1.3, required this.manca, this.sotto});

  final String nome, manca;
  final List<String> valori;
  final String? sotto;
  final double misura, alto;

  @override
  Widget build(BuildContext context) {
    final spiega = Stile.testo(14, colore: Sistem.n600);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(nome, style: spiega),
          // Un numero spezzato su due righe si detta male: piuttosto si rimpicciolisce
          if (valori.isEmpty)
            SuUnaRiga(
              manca,
              stile: Stile.numeri(misura > 26 ? 26 : misura, colore: Sistem.n500, alto: alto),
            )
          else
            Wrap(
              spacing: 24,
              children: [
                for (final v in valori)
                  SuUnaRiga(
                    v,
                    stile: Stile.numeri(
                      misura,
                      colore: Sistem.n900,
                      alto: alto,
                    ).copyWith(letterSpacing: misura > 40 ? -1 : 0),
                  ),
              ],
            ),
          if (sotto != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(sotto!, style: spiega),
            ),
        ],
      ),
    );
  }
}

/// Come [Pulsante], ma sul chiaro.
class _Pulsante extends StatelessWidget {
  const _Pulsante(this.scritta, {required this.onTap, this.primario = true});

  final String scritta;
  final VoidCallback onTap;
  final bool primario;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    fondo: primario ? Sistem.n900 : Colors.transparent,
    fondoSopra: primario ? Sistem.n800 : const Color(0x0D141311),
    fondoPremuto: primario ? Colors.black : const Color(0x17141311),
    bordo: primario ? null : Sistem.n300,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: primario ? 56 : 54, minWidth: double.infinity),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Center(
          heightFactor: 1,
          child: Text(
            scritta,
            textAlign: TextAlign.center,
            style: Stile.testo(16, colore: primario ? Sistem.n050 : Sistem.n900, peso: FontWeight.w500),
          ),
        ),
      ),
    ),
  );
}
