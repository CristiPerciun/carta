import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/giorno.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../scontrini/scatto.dart';
import 'avvio.dart';
import 'bozza.dart';
import 'coda.dart';
import 'cornice.dart';
import 'frase.dart';
import 'spesa.dart';

/// Una spesa nuova: si scrive come la si direbbe, si guarda come è stata capita, si salva.
class NuovaPage extends ConsumerStatefulWidget {
  const NuovaPage({super.key, this.progetto});

  /// L'id del progetto già scelto, quando si arriva da «Aggiungi» nella sua pagina.
  final String? progetto;

  @override
  ConsumerState<NuovaPage> createState() => _NuovaPageState();
}

class _NuovaPageState extends ConsumerState<NuovaPage> {
  static const _esempi = ['Conad 42,50 ieri', 'idraulico 480 bonifico il 7'];

  /// Sempre lo stesso, anche se si riprova: la spesa non entra due volte.
  final _id = nuovoId();
  late final _frase = TextEditingController(text: _bozza.frase);
  final _fuoco = FocusNode();
  bool _salvo = false;
  String? _errore;

  /// Quella appena salvata: la pagina la mostra ancora, mentre se ne va.
  Bozza? _salvata;

  /// Può essercene una di prima, se a metà frase si è dovuti rientrare con la password.
  Bozza get _bozza {
    final Bozza b = _salvata ?? ref.read(bozzaProvider);
    return b.spesa == null ? b : const Bozza();
  }

  @override
  void dispose() {
    _frase.dispose();
    _fuoco.dispose();
    super.dispose();
  }

  void _cambia({String? frase, Correzioni? correzioni}) {
    final f = frase ?? _bozza.frase, c = correzioni ?? _bozza.correzioni;
    ref.read(bozzaProvider.notifier).scrivi(Bozza(frase: f, correzioni: c, piena: f.trim().isNotEmpty || !c.nessuna));
    if (_errore != null) setState(() => _errore = null);
  }

  void _usa(String esempio) {
    _frase.value = TextEditingValue(
      text: esempio,
      selection: TextSelection.collapsed(offset: esempio.length),
    );
    _cambia(frase: esempio);
  }

  /// La frase com'è stata capita, con sopra le correzioni fatte a mano.
  FraseLetta _valori() {
    final c = _bozza.correzioni, avvio = ref.read(avvioProvider).value ?? const Avvio();
    var letta = leggiFrase(_bozza.frase, oggi: ref.read(oggiProvider), avvio: avvio);
    // Arrivando da un progetto è già il suo, come se la frase lo dicesse: finché non ne nomina un altro, o non lo si
    // cambia a mano
    if (c.progetto == null && letta.progetto == null && avvio.progetto(widget.progetto) != null) {
      letta = Correzioni(
        progetto: (widget.progetto,),
        ambito: Ambito.casa,
        categoria: letta.categoria ?? avvio.categoria('casa')?.id,
      ).su(letta);
    }
    final v = c.su(letta);
    // Il lavoro di un progetto è di casa, finché non si dice il contrario
    return c.progetto?.$1 != null && c.ambito == null ? const Correzioni(ambito: Ambito.casa).su(v) : v;
  }

  /// La foto al posto della frase. La fotocamera si apre subito, dentro il tocco: dopo un'attesa iPhone non la aprirebbe.
  /// Se c'è qualcosa di scritto prima si chiede, e il tocco che vale è quello della risposta.
  Future<void> _scatta() async {
    final progetto = _valori().progetto;
    if (_bozza.piena) {
      if (!await lasciaBozza(context) || !mounted) return;
      _frase.clear();
    }
    scatta(context, progetto: progetto);
  }

  Future<void> _salva() async {
    final v = _valori();
    if (_salvo) return;
    if (!v.completa) return _fuoco.requestFocus();
    _salvo = true;
    final spesa = Spesa(
      id: _id,
      importo: v.importo!,
      data: v.data,
      descrizione: v.descrizione,
      categoria: v.categoria ?? Categoria.senza,
      ambito: v.ambito,
      pagamento: v.pagamento,
      progetto: v.progetto,
      detrazione: v.progetto != null && (_bozza.correzioni.detrazione ?? false),
      modificata: DateTime.now().millisecondsSinceEpoch,
    );
    try {
      await ref.read(codaProvider.notifier).salva(spesa);
    } catch (e) {
      _salvo = false;
      if (mounted) setState(() => _errore = fraseErrore(e));
      return;
    }
    if (!mounted) return;
    _salvata = _bozza;
    ref.read(bozzaProvider.notifier).svuota();

    final oggi = ref.read(oggiProvider), router = GoRouter.of(context), da = widget.progetto;
    final fa = giorniTra(spesa.data, oggi);
    // Nella pagina del progetto si vede subito, se è rimasta sua; nel mese, se è tra le ultime
    final siVede = da == null ? fa == 0 || fa == 1 : spesa.progetto == da;
    avvisa(
      ScaffoldMessenger.of(context),
      'Salvata: ${nomeEImporto(spesa)}${fa == 0 ? '' : ', ${quando(spesa.data, oggi)}'}',
      azione: siVede ? null : 'Vedi',
      onAzione: () => router.go('/spese/${AnnoMese.di(spesa.data)}'),
    );
    if (da == null) {
      router.go('/', extra: _id);
    } else {
      router.canPop() ? router.pop() : router.go('/progetti/$da');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..watch(bozzaProvider)
      ..watch(oggiProvider)
      ..watch(avvioProvider);
    final v = _valori();
    return Cornice(
      titolo: 'Nuova spesa',
      onSalva: _salva,
      messaggio:
          _errore ??
          (!_bozza.piena
              ? 'Oppure tocca le righe e riempile a mano'
              : v.importo == null
              ? "Manca l'importo"
              : v.descrizione.isEmpty
              ? 'Manca il negozio o che cosa hai comprato'
              : 'Tocca una riga per correggerla'),
      allarme: _errore != null,
      azioni: Row(
        children: [
          Premibile(
            onTap: _scatta,
            etichetta: 'Scatta lo scontrino',
            bordo: Sistem.bordoForte,
            child: const SizedBox.square(dimension: 54, child: Center(child: Icona(Icone.foto, lato: 22))),
          ),
          const SizedBox(width: 8),
          Expanded(child: Pulsante('Salva la spesa', alto: 56, onTap: v.completa ? _salva : null)),
        ],
      ),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Text('Scrivila come la diresti', style: Stile.testo(14, colore: Sistem.tenue)),
          ),
          const SizedBox(height: 8),
          Semantics(
            label: 'Scrivila come la diresti',
            child: TextField(
              controller: _frase,
              focusNode: _fuoco,
              autofocus: true,
              // Tornando qui da un foglio si continua la frase, non la si riscrive da capo
              selectAllOnFocus: false,
              style: Stile.testo(19, colore: Sistem.forte),
              // Conad e Tecnomat non sono errori di battitura
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 15.75)),
              onChanged: (testo) => _cambia(frase: testo),
              onSubmitted: (_) => invioSalva ? _salva() : _fuoco.unfocus(),
            ),
          ),
          AnimatedCrossFade(
            duration: durata(context, Sistem.normale),
            sizeCurve: Sistem.curva,
            crossFadeState: _bozza.frase.isEmpty ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final esempio in _esempi) _Esempio(esempio, onTap: () => _usa(esempio))],
              ),
            ),
            secondChild: const SizedBox(width: double.infinity),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
            child: Semantics(header: true, child: Text('Ho capito così', style: Stile.titolo(16))),
          ),
          RigheSpesa(
            v,
            // Le detrazioni sono per i lavori di casa: di una spesa senza progetto non se ne parla
            detrazione: v.progetto == null ? null : _bozza.correzioni.detrazione ?? false,
            onCorretta: (c) => _cambia(correzioni: _bozza.correzioni.piu(c)),
          ),
        ],
      ),
    );
  }
}

class _Esempio extends StatelessWidget {
  const _Esempio(this.scritta, {required this.onTap});

  final String scritta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Premibile(
    onTap: onTap,
    bordo: Sistem.bordoForte,
    raggio: 999,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 42),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        child: Center(widthFactor: 1, heightFactor: 1, child: Text(scritta, style: Stile.testo(13))),
      ),
    ),
  );
}
