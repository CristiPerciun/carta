import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/giorno.dart';
import '../comune/oggi.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import 'avvio.dart';
import 'bozza.dart';
import 'coda.dart';
import 'cornice.dart';
import 'frase.dart';
import 'spesa.dart';

/// Una spesa nuova: si scrive come la si direbbe, si guarda come è stata capita, si salva.
class NuovaPage extends ConsumerStatefulWidget {
  const NuovaPage({super.key});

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
    final c = _bozza.correzioni;
    final v = c.su(
      leggiFrase(_bozza.frase, oggi: ref.read(oggiProvider), avvio: ref.read(avvioProvider).value ?? const Avvio()),
    );
    // Il lavoro di un progetto è di casa, finché non si dice il contrario
    return c.progetto?.$1 != null && c.ambito == null ? const Correzioni(ambito: Ambito.casa).su(v) : v;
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

    final oggi = ref.read(oggiProvider), router = GoRouter.of(context);
    final fa = giorniTra(spesa.data, oggi);
    avvisa(
      ScaffoldMessenger.of(context),
      'Salvata: ${nomeEImporto(spesa)}${fa == 0 ? '' : ', ${quando(spesa.data, oggi)}'}',
      // Tra le ultime del mese si vede subito; una più vecchia va mostrata dov'è
      azione: fa == 0 || fa == 1 ? null : 'Vedi',
      onAzione: () => router.go('/spese/${AnnoMese.di(spesa.data)}'),
    );
    router.go('/', extra: _id);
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
      azioni: Pulsante('Salva la spesa', alto: 56, onTap: v.completa ? _salva : null),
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
          RigheSpesa(v, onCorretta: (c) => _cambia(correzioni: _bozza.correzioni.piu(c))),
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
