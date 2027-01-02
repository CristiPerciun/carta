// Uno scontrino del server, finché una pagina lo guarda, e quello che gli si può fare. Vuole la rete: senza, le pagine
// dicono la frase dell'errore e tengono quello che è scritto. Quelli che si possono ancora rendere si rivedono anche senza.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../accesso/sessione.dart';
import '../comune/deposito.dart';
import '../comune/giorno.dart';
import '../comune/oggi.dart';
import '../comune/rete.dart';
import '../spese/archivio.dart';
import '../spese/coda.dart';
import '../spese/spesa.dart';
import 'scontrino.dart';

const _fuori = ErroreRete(TipoErrore.sessione, "L'accesso è scaduto: entra di nuovo.");

/// Gli scontrini confermati che possono servire per un reso, come li ha dati il server l'ultima volta. La scheda per la cassa
/// si apre in negozio, e lì spesso il telefono non prende.
class _Ricordati {
  _Ricordati(this._deposito, String email, this._oggi) : _tutti = '${Chiavi(email).tutte}scontrino/';

  final Deposito _deposito;
  final String _tutti;
  final DateTime _oggi;

  /// Per quanti giorni si tiene uno scontrino che non ha un limite per il reso, o che si è aperto mentre era in garanzia: chi
  /// va in negozio di solito l'ha guardato prima di uscire di casa.
  static const _senzaLimite = 60;

  Future<Scontrino?> leggi(String id) async {
    final chiave = '$_tutti$id';
    try {
      final voce = (await _deposito.leggi(chiave))[chiave];
      if (voce == null) return null;
      return Scontrino.daJson((jsonDecode(voce) as Map<String, dynamic>)['scontrino'] as Map<String, dynamic>);
    } catch (_) {
      return null; // il deposito non si apre, o l'ha scritto una versione diversa: si aspetta il server
    }
  }

  /// Tiene [risposta] se può ancora servire, altrimenti la toglie; e con l'occasione toglie quelli scaduti. Se il telefono non
  /// ci riesce si va avanti: sul server c'è.
  Future<void> tieni(String id, [Map<String, dynamic>? risposta]) async {
    try {
      final fino = risposta == null ? null : _fino(Scontrino.daJson(risposta), _oggi);
      final voci = await _deposito.leggi(_tutti);
      await _deposito.scrivi({
        for (final MapEntry(:key, :value) in voci.entries)
          if (_scaduto(value)) key: null,
        '$_tutti$id': fino == null || fino.isBefore(_oggi)
            ? null
            : jsonEncode({'fino': iso(fino), 'scontrino': risposta}),
      });
    } catch (_) {
      // si riscriverà la prossima volta che lo si apre
    }
  }

  /// L'ultimo giorno in cui può servire, o null se non serve.
  static DateTime? _fino(Scontrino s, DateTime oggi) {
    if (s.stato != StatoScontrino.confermato) return null;
    final date = [
      ?s.resoEntro ?? (s.data == null ? null : piuGiorni(s.data!, _senzaLimite)),
      if (s.legge case final legge? when !legge.isBefore(oggi))
        if (piuGiorni(oggi, _senzaLimite) case final tra) legge.isBefore(tra) ? legge : tra,
    ];
    return date.isEmpty ? null : date.reduce((a, b) => b.isAfter(a) ? b : a);
  }

  bool _scaduto(String voce) {
    try {
      return daIso((jsonDecode(voce) as Map<String, dynamic>)['fino'] as String).isBefore(_oggi);
    } catch (_) {
      return true;
    }
  }
}

class ScontrinoNotifier extends AsyncNotifier<Scontrino> {
  ScontrinoNotifier(this.id);

  final String id;

  ApiCarta get _api => ref.read(apiProvider) ?? (throw _fuori);

  late _Ricordati _ricordati;

  /// Subito quello ricordato, se c'è, e poi quello del server. Se il server non risponde resta il primo, insieme all'errore.
  @override
  Future<Scontrino> build() async {
    final ref = this.ref, api = ref.watch(apiProvider);
    if (api == null) throw _fuori;
    final ricordati = _Ricordati(ref.watch(depositoProvider), api.email, ref.read(oggiProvider));
    _ricordati = ricordati;
    final ricordato = await ricordati.leggi(id);
    if (ricordato != null && ref.mounted) state = AsyncData(ricordato);
    try {
      final risposta = await api.chiama('GET', '/scontrini/$id'), letto = _capito(risposta);
      unawaited(ricordati.tieni(id, risposta));
      return letto;
    } on ErroreRete catch (e) {
      if (e.tipo == TipoErrore.rifiutata) unawaited(ricordati.tieni(id)); // il server non ce l'ha più
      rethrow;
    }
  }

  static Scontrino _capito(Map<String, dynamic> j) => Rete.capisci(() => Scontrino.daJson(j));

  void _metti(Map<String, dynamic> risposta) {
    final nuovo = _capito(risposta);
    unawaited(_ricordati.tieni(id, risposta));
    if (ref.mounted) state = AsyncData(nuovo);
  }

  /// Guarda se è cambiato. Se il server non risponde resta quello che si vedeva; la prima volta invece lo si dice.
  Future<void> rileggi() async {
    if (!state.hasValue) return ref.invalidateSelf();
    try {
      _metti(await _api.chiama('GET', '/scontrini/$id'));
    } on ErroreRete {
      // si guarderà di nuovo
    }
  }

  /// Fa una modifica, e quando è riuscita fa rileggere anche il mese: lì ci sono le spese e «Ti aspettano».
  Future<T> _cambia<T>(Future<T> Function(ApiCarta api) fai) async {
    // Presi adesso: se intanto la pagina si chiude, con lei se ne va anche ref
    final api = _api, rileggi = ref.read(rileggiProvider);
    final esito = await fai(api);
    unawaited(rileggi());
    return esito;
  }

  /// Prova a leggerlo adesso, senza aspettare che ci riprovi da solo.
  Future<void> leggi() => _cambia((api) async => _metti(await api.chiama('POST', '/scontrini/$id/leggi')));

  /// Negozio, articoli, una spesa per progetto e il limite del reso, tutto in un colpo. [corpo] è quello di API.md; [sua] la
  /// spesa scritta a mano che diventa quella dello scontrino (R18).
  Future<void> conferma(Map<String, dynamic> corpo, {Spesa? sua}) {
    final coda = ref.read(codaProvider.notifier);
    final inCoda = ref.read(codaProvider).any((o) => o.id == sua?.id);
    return _cambia((api) async {
      if (inCoda) await coda.invia(); // prima arriva lei, così si tiene il suo nome
      final j = await api.chiama('PUT', '/scontrini/$id/conferma', corpo);
      _metti(j['scontrino'] as Map<String, dynamic>);
      // Se il server non l'aveva voluta non c'è più niente da sistemare: adesso ce l'ha, con il suo scontrino
      if (inCoda) coda.scarta(sua!.id).ignore();
    });
  }

  /// Se è già registrato, con i dati corretti qui e non ancora confermati: [documento] è quello di API.md. Null se il server non
  /// lo sa dire, perché è di prima: allora ci pensa quando si conferma.
  Future<Controllo?> doppione(Map<String, dynamic> documento) async {
    try {
      final j = await _api.chiama('POST', '/scontrini/$id/doppione', documento);
      return Rete.capisci<Controllo>(() => Controllo.daJson(j['controllo'] as Map<String, dynamic>));
    } on ErroreRete catch (e) {
      if (e.tipo == TipoErrore.rifiutata) return null;
      rethrow;
    }
  }

  /// Con lui se ne vanno le sue spese e i rimborsi.
  Future<void> scarta() => _cambia((api) async {
    await api.chiama('DELETE', '/scontrini/$id');
    await _ricordati.tieni(id);
  });

  /// «Lascia stare»: non lo ricorda più. O il contrario.
  Future<void> chiudiReso(bool chiuso) =>
      _cambia((api) async => _metti(await api.chiama('PUT', '/scontrini/$id/reso', {'chiuso': chiuso})));

  /// [quanti] pezzi di ogni riga, in millesimi. [rimborso] è l'id della spesa negativa che nasce: riprovando è lo stesso. [foglio] è
  /// lo scontrino del reso, se lo si è fotografato: il giorno è il suo, e da qui in poi è a posto.
  Future<void> rimborsa(String rimborso, {required Map<int, int> quanti, required int importo, Scontrino? foglio}) =>
      _cambia((api) async {
        final j = await api.chiama('PUT', '/scontrini/$id/rimborsi/$rimborso', {
          'righe': [
            for (final MapEntry(key: riga, value: quantita) in quanti.entries) {'riga': riga, 'quantita': quantita},
          ],
          'importo': importo,
          'data': _delReso(foglio?.data, state.value?.data),
          'modificata': ref.read(oraProvider)().millisecondsSinceEpoch,
          if (foglio != null) 'da': foglio.id,
        });
        _metti(j['scontrino'] as Map<String, dynamic>);
        if (foglio != null && ref.mounted) ref.invalidate(scontrinoProvider(foglio.id));
      });

  /// Il giorno di un reso: quello che c'è sul suo scontrino, se può essere giusto. Letto male può venire prima dell'acquisto, o dopo
  /// oggi: allora vale oggi.
  String _delReso(DateTime? reso, DateTime? comprato) {
    final oggi = ref.read(oggiProvider);
    final giusto = reso != null && !reso.isAfter(oggi) && (comprato == null || !reso.isBefore(comprato));
    return iso(giusto ? reso : oggi);
  }

  /// Questo è lo scontrino di un reso, e quello che si è reso era una [spesa] scritta a mano: lì nasce il rimborso.
  Future<void> segnaSuUnaSpesa(String rimborso, SpesaPossibile spesa, int importo) => _cambia((api) async {
    await api.chiama('PUT', '/scontrini/$id/reso/$rimborso', {
      'spesa': spesa.id,
      'importo': importo,
      'data': _delReso(state.value?.data, spesa.data),
      'modificata': ref.read(oraProvider)().millisecondsSinceEpoch,
    });
    if (ref.mounted) ref.invalidateSelf();
  });

  /// I pezzi tornano «non resi», e lo scontrino del reso torna ad aspettare.
  Future<void> togliReso(ResoFatto reso) => _cambia((api) async {
    for (final spesa in reso.spese) {
      await api.chiama('DELETE', '/spese/$spesa');
    }
    _metti(await api.chiama('GET', '/scontrini/$id'));
  });
}

final scontrinoProvider = AsyncNotifierProvider.autoDispose.family<ScontrinoNotifier, Scontrino, String>(
  ScontrinoNotifier.new,
  // Se non arriva lo si dice, con «Riprova»: provare ancora di nascosto farebbe solo aspettare di più
  retry: (_, _) => null,
);

extension ScontrinoDaMostrare on AsyncValue<Scontrino> {
  /// Lo scontrino, anche se adesso il server non risponde; ma non se ha risposto che non ce l'ha più.
  Scontrino? get daMostrare => switch (error) {
    ErroreRete(tipo: TipoErrore.rifiutata) => null,
    _ => value,
  };
}

/// Una foto o un documento del server. Resta qualche minuto anche dopo aver chiuso la pagina: passando dalla spesa alla
/// foto e indietro non si riscarica ogni volta un megabyte.
final fileProvider = FutureProvider.autoDispose.family<Uint8List, String>((ref, id) async {
  final api = ref.watch(apiProvider);
  if (api == null) throw _fuori;
  final byte = await api.scarica('/file/$id');
  final tieni = ref.keepAlive(), basta = Timer(const Duration(minutes: 5), tieni.close);
  ref.onDispose(basta.cancel);
  return byte;
}, retry: (_, _) => null);

/// Guarda ogni tanto se è cambiato qualcosa: qualche volta subito, poi sempre più di rado, e mai mentre l'app è nascosta.
class Segui {
  Segui(this._guarda) {
    _ascolto = AppLifecycleListener(
      onHide: () {
        _nascosta = true;
        _prossima?.cancel();
      },
      onShow: () {
        _nascosta = false;
        _guardate = 0; // chi torna vuole sapere adesso
        if (_serve) _aspetta(Duration.zero);
      },
    );
  }

  static const _secondi = [2, 3, 5, 8, 13, 20, 30, 60, 120, 300];

  final Future<void> Function() _guarda;
  late final AppLifecycleListener _ascolto;
  Timer? _prossima;
  int _guardate = 0;
  bool _serve = false, _nascosta = false;

  /// Vero finché c'è qualcosa da seguire. Si può dire a ogni ridisegno.
  set serve(bool serve) {
    if (serve == _serve) return;
    _serve = serve;
    _guardate = 0;
    serve ? _programma() : _prossima?.cancel();
  }

  void _programma() => _aspetta(Duration(seconds: _secondi[_guardate]));

  void _aspetta(Duration quanto) {
    _prossima?.cancel();
    if (_nascosta) return;
    _prossima = Timer(quanto, () async {
      if (_guardate < _secondi.length - 1) _guardate++;
      await _guarda();
      if (_serve) _programma();
    });
  }

  void basta() {
    _serve = false;
    _prossima?.cancel();
    _ascolto.dispose();
  }
}
