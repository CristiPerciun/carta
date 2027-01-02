// Lo scontrino che si sta fotografando, dal primo tocco fino a «Va bene». Sta qui e non nella pagina: la fotocamera si apre
// prima che la pagina ci sia, e se la sessione scade a metà le foto si devono ritrovare dopo essere rientrati.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../accesso/sessione.dart';
import '../comune/eventi.dart';
import '../comune/file.dart';
import '../comune/parti.dart';
import '../comune/ritaglio.dart';
import '../spese/spesa.dart';
import 'coda_foto.dart';

/// Un pezzo dello scontrino, e se viene dalla fotocamera: «Rifai» riapre quella, o la scelta dei file.
typedef Pezzo = ({FileScelto file, bool fotocamera});

@immutable
class Scatto {
  const Scatto({
    required this.id,
    this.pezzi = const [],
    this.scelto = 0,
    this.progetto,
    this.alPostoDi,
    this.originale,
    this.inArrivo = false,
    this.errore,
  });

  /// Sempre lo stesso anche se si riprova a salvarlo: lo scontrino non entra due volte.
  final String id;
  final List<Pezzo> pezzi;

  /// Quello che si guarda in grande.
  final int scelto;

  /// L'id del progetto, o null.
  final String? progetto;

  /// L'id di uno scontrino illeggibile che si sta rifacendo.
  final String? alPostoDi;

  /// L'id dello scontrino di cui questo è il reso, se si è partiti da lì.
  final String? originale;

  /// Vero mentre la fotocamera è aperta, o una foto si sta preparando o tagliando.
  final bool inArrivo;

  /// Perché l'ultima cosa chiesta non è riuscita.
  final String? errore;

  Scatto con({
    List<Pezzo>? pezzi,
    int? scelto,
    String? Function()? progetto,
    bool? inArrivo,
    String? Function()? errore,
  }) => Scatto(
    id: id,
    pezzi: pezzi ?? this.pezzi,
    scelto: scelto ?? this.scelto,
    progetto: progetto == null ? this.progetto : progetto(),
    alPostoDi: alPostoDi,
    originale: originale,
    inArrivo: inArrivo ?? this.inArrivo,
    errore: errore == null ? this.errore : errore(),
  );
}

class ScattoNotifier extends Notifier<Scatto> {
  @override
  Scatto build() => Scatto(id: nuovoId());

  /// Vero mentre si sta già chiedendo se buttarle via: un altro «indietro» non fa comparire una seconda domanda.
  bool inDomanda = false;

  /// Cambia quando si ricomincia: la foto di uno scatto già lasciato non deve comparire in quello dopo.
  Object _giro = Object();

  /// Quante cose si aspettano: chi tocca «Rifai» mentre una foto si taglia ne aspetta due.
  int _attese = 0;

  /// Con foto non ancora al sicuro, o mentre si aspetta la fotocamera, una versione nuova dell'app non ricarica la pagina.
  void _metti(Scatto nuovo) {
    state = nuovo;
    segnaOccupato('scatto', nuovo.pezzi.isNotEmpty || nuovo.inArrivo);
  }

  /// Da un tocco: apre la fotocamera. Se c'erano foto non salvate si ritrovano quelle.
  void comincia({String? progetto, String? alPostoDi, String? originale}) {
    if (state.pezzi.isNotEmpty) return;
    _ricomincia(Scatto(id: nuovoId(), progetto: progetto, alPostoDi: alPostoDi, originale: originale));
    prendi(fotocamera: true);
  }

  void _ricomincia(Scatto nuovo) {
    _giro = Object();
    _attese = 0;
    _metti(nuovo);
  }

  /// Aggiunge un pezzo, o prende il posto di [alPosto]. Da chiamare dentro un tocco: la fotocamera si apre subito.
  Future<void> prendi({required bool fotocamera, int? alPosto}) => _aspetta(
    ref.read(prendiFileProvider)(fotocamera: fotocamera, scontrino: true),
    seNo: 'Non riesco a prendere la foto. Riprova.',
    (file) {
      final pezzo = (file: file, fotocamera: fotocamera), pezzi = [...state.pezzi];
      final posto = alPosto != null && alPosto < pezzi.length ? alPosto : pezzi.length;
      posto < pezzi.length ? pezzi[posto] = pezzo : pezzi.add(pezzo);
      _metti(state.con(pezzi: pezzi, scelto: posto));
    },
  );

  /// Taglia in altri [angoli] il pezzo [quale]. Finché non è pronto, e anche se non ci si riesce, resta quello di prima.
  Future<void> ritaglia(int quale, Angoli angoli) async {
    final prima = state.pezzi[quale], taglio = prima.file.taglio;
    if (taglio == null) return;
    // Se intanto l'ha tolto, o rifatto, questo non serve più a nessuno
    int dove() => state.pezzi.indexOf(prima);
    await _aspetta(
      taglio.rifai(angoli),
      seNo: 'Non riesco a tagliare la foto. Riprova.',
      serve: () => dove() >= 0,
      (file) => _metti(state.con(pezzi: [...state.pezzi]..[dove()] = (file: file, fotocamera: prima.fotocamera))),
    );
  }

  /// Quando [arriva] un file lo dà a [fai], e intanto vale [Scatto.inArrivo]. Se non riesce si legge perché, o [seNo] se
  /// nessuno l'aveva previsto. Quello che non [serve] più, o arriva quando si è già ricominciato, si butta.
  Future<void> _aspetta(
    Future<FileScelto?> arriva,
    void Function(FileScelto file) fai, {
    required String seNo,
    bool Function()? serve,
  }) async {
    final giro = _giro;
    _attese++;
    _metti(state.con(inArrivo: true, errore: () => null));
    FileScelto? file;
    String? errore;
    try {
      file = await arriva;
    } on ErroreFile catch (e) {
      errore = e.messaggio;
    } catch (_) {
      errore = seNo; // la pagina non resta ad aspettare
    }
    if (giro != _giro) return;
    final buono = serve?.call() ?? true;
    if (buono && file != null) fai(file);
    _metti(state.con(inArrivo: --_attese > 0, errore: buono && errore != null ? () => errore : null));
  }

  void guarda(int quale) => _metti(state.con(scelto: quale));

  void togli(int quale) {
    final pezzi = [...state.pezzi]..removeAt(quale);
    _metti(state.con(pezzi: pezzi, scelto: quale < pezzi.length ? quale : pezzi.length - 1, errore: () => null));
  }

  void scegliProgetto(String? id) => _metti(state.con(progetto: () => id));

  /// Vero quando è al sicuro sul telefono: da lì in poi ci pensa la coda. Se non ci riesce lo dice, e le foto restano qui.
  Future<bool> salva() async {
    final s = state;
    try {
      await ref
          .read(codaFotoProvider.notifier)
          .aggiungi(
            s.id,
            [for (final p in s.pezzi) p.file],
            progetto: s.progetto,
            alPostoDi: s.alPostoDi,
            originale: s.originale,
          );
    } catch (e) {
      _metti(state.con(errore: () => fraseErrore(e)));
      return false;
    }
    svuota();
    return true;
  }

  void svuota() => _ricomincia(Scatto(id: nuovoId()));
}

final scattoProvider = NotifierProvider<ScattoNotifier, Scatto>(ScattoNotifier.new);

/// Apre la fotocamera, e sotto la pagina dove si vedrà la foto. Da chiamare dentro un tocco. [originale]: si fotografa il reso di
/// quello scontrino.
void scatta(BuildContext context, {String? progetto, String? alPostoDi, String? originale}) {
  final app = ProviderScope.containerOf(context, listen: false);
  app.read(scattoProvider.notifier).comincia(progetto: progetto, alPostoDi: alPostoDi, originale: originale);
  context.push('/scatta');
}

/// Chiamata prima di lasciare «Scatta»: se ci sono foto non ancora al sicuro chiede. Vero se si può andare.
Future<bool> lasciaScatto(BuildContext context) async {
  final app = ProviderScope.containerOf(context, listen: false), router = GoRouter.of(context);
  // Con «indietro» e «avanti» del browser go_router rifà tutte le pagine aperte, e chiede anche a questa quando si apre o si
  // chiude solo il taglio, che le sta sopra
  final verso = router.routeInformationProvider.value.uri.path;
  if (verso.startsWith('/scatta') && verso != router.state.uri.path) return true;
  final quante = app.read(scattoProvider).pezzi.length, notifier = app.read(scattoProvider.notifier);
  // Se è l'accesso a essere scaduto non si chiede niente: le foto restano, e si ritrovano dopo essere rientrati
  if (app.read(sessioneProvider).value != null) {
    if (quante > 0) {
      if (notifier.inDomanda) return false;
      notifier.inDomanda = true;
      final via = await chiedi(
        context,
        domanda: quante == 1 ? 'Butti via la foto?' : 'Butti via le foto?',
        spiegazione: 'Lo scontrino non è ancora salvato.',
        si: 'Butta via',
        no: quante == 1 ? 'Tienila' : 'Tienile',
      );
      notifier.inDomanda = false;
      if (!via) return false;
      // Chiuso il taglio, nella storia del browser ci sono due «Scatta» di fila: «indietro» porta dall'una all'altra, e si
      // resterebbe qui senza più niente
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (router.state.uri.path == '/scatta') router.canPop() ? router.pop() : router.go('/');
      });
    }
    notifier.svuota();
  }
  // Nella storia del browser la pagina lascia il posto a quella dopo: con «indietro» non si riapre, vuota
  if (context.mounted) Router.neglect(context, () {});
  return true;
}
