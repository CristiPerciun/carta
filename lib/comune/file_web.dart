import 'dart:async';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:web/web.dart' as web;

import 'file.dart';
import 'ritaglio.dart';
import 'ritaglio_ricerca.dart';

/// Quello che manda via la scelta di prima, se è rimasta aperta: i browser più vecchi non dicono quando la si annulla.
void Function()? _lasciaPerdere;

/// Fino a [web.HTMLElement.click] deve succedere tutto subito: iPhone apre la fotocamera solo dentro un tocco.
Future<FileScelto?> prendiFile({bool fotocamera = false, int massimo = pesoMassimo, bool scontrino = false}) {
  _lasciaPerdere?.call();
  final scelto = Completer<web.File?>();
  final campo = web.HTMLInputElement()
    ..type = 'file'
    ..accept = fotocamera ? 'image/*' : 'image/*,application/pdf'
    ..style.display = 'none';
  if (fotocamera) campo.setAttribute('capture', 'environment');

  void finisci(web.File? file) {
    campo.remove();
    if (!scelto.isCompleted) scelto.complete(file);
  }

  _lasciaPerdere = () => finisci(null);
  campo
    ..addEventListener('change', ((web.Event _) => finisci(campo.files?.item(0))).toJS)
    ..addEventListener('cancel', ((web.Event _) => finisci(null)).toJS);
  // Nella pagina e non per aria: senza un posto Safari può buttarlo via mentre la fotocamera è aperta
  web.document.body!.append(campo);
  campo.click();
  return scelto.future.then((file) => file == null ? null : prepara(file, massimo: massimo, scontrino: scontrino));
}

/// Un PDF resta com'è, una foto diventa un JPEG dritto, piccolo e senza posizione; di quella di uno [scontrino] resta
/// solo lui. Che cosa sia lo dice il contenuto, con le stesse regole del server (carta-sv/documenti.py): così un no si
/// sente subito, e non quando la foto è già in viaggio.
Future<FileScelto> prepara(web.File file, {int massimo = pesoMassimo, bool scontrino = false}) async {
  if (file.size == 0) throw const ErroreFile('Questo file è vuoto.');
  final String inizio, fine;
  try {
    inizio = String.fromCharCodes(await _byte(file.slice(0, 1024)));
    fine = String.fromCharCodes(await _byte(file.slice(max(0, file.size - 2048))));
  } catch (_) {
    throw const ErroreFile('Non riesco a leggere questo file. Forse non è ancora stato scaricato sul telefono.');
  }
  if (inizio.contains('%PDF-')) {
    if (file.size > massimo) {
      throw ErroreFile(
        'Questo PDF pesa ${(file.size / (1 << 20)).ceil()} MB, e se ne possono mandare al massimo ${massimo >> 20}.',
      );
    }
    if (!fine.contains('%%EOF')) {
      throw const ErroreFile('Questo PDF è rovinato o incompleto: scaricalo di nuovo, o fotografalo.');
    }
    return FileScelto(byte: await _byte(file), nome: file.name, tipo: 'application/pdf');
  }
  if (scontrino) {
    if (await _scontrino(file) case final pronta?) return pronta;
  } else {
    final foto = await _conLaFoto(file, (foto) => _intera(foto, _latoMassimo, .8));
    if (foto != null) return FileScelto(byte: foto, nome: file.name, tipo: 'image/jpeg');
  }
  throw ErroreFile(
    // Le foto di iPhone lasciate nel loro formato: Safari le apre, gli altri browser no
    inizio.startsWith('ftyp', 4)
        ? 'Questa foto è in un formato che questo browser non apre (HEIC): salvala come JPEG e riprova.'
        : file.type.startsWith('image/')
        ? 'Questa foto non si apre: forse il file è rovinato.'
        : 'Questo file non è una foto né un PDF.',
  );
}

Future<Uint8List> _byte(web.Blob dati) async => (await dati.arrayBuffer().toDart).toDart.asUint8List();

/// Il lato lungo di una foto pronta: di più non serve nemmeno a chi la legge, e occuperebbe solo spazio.
const _latoMassimo = 2576;

/// Quello della foto intera che si guarda mentre si sistema il taglio.
const _latoIntera = 1400;

/// Oltre tanti punti (una foto da 100 megapixel) aprirla potrebbe far chiudere l'app a un telefono.
const _puntiMassimi = 100000000;

/// Apre la foto, la dà a [fai] e subito dopo restituisce la memoria, senza aspettare che lo faccia il browser: su
/// iPhone è quella che manca prima. I byte del file non passano mai di qui. Null se il browser non sa aprirla.
Future<T?> _conLaFoto<T extends Object>(web.File file, Future<T> Function(web.HTMLImageElement foto) fai) async {
  final indirizzo = web.URL.createObjectURL(file), foto = web.HTMLImageElement();
  try {
    final aperta = Completer<bool>();
    foto
      ..onload = ((web.Event _) => aperta.complete(true)).toJS
      ..onerror = ((JSAny? _) => aperta.complete(false)).toJS
      ..src = indirizzo;
    if (!await aperta.future) return null;
    final largo = foto.naturalWidth, alto = foto.naturalHeight;
    if (largo == 0 || alto == 0) return null;
    if (largo * alto > _puntiMassimi) throw const ErroreFile('Questa foto è troppo grande: rifalla più piccola.');
    try {
      await foto.decode().toDart; // da parte, senza fermare la pagina: la parte più lunga è questa
    } catch (_) {
      // Safari a volte rinuncia: allora la apre quando la si disegna
    }
    return await fai(foto);
  } finally {
    foto
      ..onload = null
      ..onerror = null
      ..src = '';
    web.URL.revokeObjectURL(indirizzo);
  }
}

/// Una tela di [largo]×[alto] punti, che si restituisce appena [fai] ha finito. [letta]: se poi se ne leggono i punti.
Future<T> _suTela<T>(
  int largo,
  int alto,
  Future<T> Function(web.HTMLCanvasElement tela, web.CanvasRenderingContext2D penna) fai, {
  bool letta = false,
}) async {
  final tela = web.HTMLCanvasElement()
    ..width = largo
    ..height = alto;
  try {
    final come = web.CanvasRenderingContext2DSettings(willReadFrequently: letta);
    // Sotto ci va il bianco: un JPEG non ha trasparenze, e quello che era trasparente diventerebbe nero
    final penna = (tela.getContext('2d', come)! as web.CanvasRenderingContext2D)
      ..fillStyle = '#fff'.toJS
      ..fillRect(0, 0, largo, alto)
      ..imageSmoothingQuality = 'high';
    return await fai(tela, penna);
  } finally {
    tela
      ..width = 0
      ..height = 0;
  }
}

Future<Uint8List> _jpeg(web.HTMLCanvasElement tela, double qualita) async {
  final pronta = Completer<web.Blob?>();
  tela.toBlob(((web.Blob? b) => pronta.complete(b)).toJS, 'image/jpeg', qualita.toJS);
  final blob = await pronta.future;
  if (blob == null) throw const ErroreFile('Non riesco a preparare questa foto: forse il telefono ha poca memoria.');
  return _byte(blob);
}

/// Tutta la foto, con il lato lungo al massimo [lato]. Ridisegnandola il browser la raddrizza, e del file di prima non
/// resta niente: né la posizione, né il modello del telefono.
Future<Uint8List> _intera(web.HTMLImageElement foto, int lato, double qualita) {
  final largo = foto.naturalWidth, alto = foto.naturalHeight, scala = min(1.0, lato / max(largo, alto));
  final w = max(1, (largo * scala).round()), h = max(1, (alto * scala).round());
  return _suTela(w, h, (tela, penna) {
    penna.drawImage(foto, 0, 0, w, h);
    return _jpeg(tela, qualita);
  });
}

Uint8List _punti(web.CanvasRenderingContext2D penna, int largo, int alto) =>
    penna.getImageData(0, 0, largo, alto).data.toDart.buffer.asUint8List();

/// Un attimo alla pagina, per ridisegnarsi, in mezzo a un lavoro lungo.
Future<void> _respiro() => Future<void>.delayed(Duration.zero);

/// Lo scontrino dentro la foto, guardandola in piccolo.
Future<Foglio> _cercalo(web.HTMLImageElement foto) async {
  final scala = min(1.0, latoRicerca / max(foto.naturalWidth, foto.naturalHeight));
  final w = max(1, (foto.naturalWidth * scala).round()), h = max(1, (foto.naturalHeight * scala).round());
  final punti = await _suTela(w, h, letta: true, (_, penna) async {
    penna.drawImage(foto, 0, 0, w, h);
    return _punti(penna, w, h);
  });
  return cercaFoglio(punti, w, h, respiro: _respiro);
}

/// Solo quello che sta tra gli [angoli], raddrizzato. Si parte dalla foto com'è, e non da una rimpicciolita: uno
/// scontrino preso da lontano resta nitido.
Future<Uint8List> _tagliata(web.HTMLImageElement foto, Angoli angoli) async {
  final largo = foto.naturalWidth, alto = foto.naturalHeight, punti = angoli.su(largo, alto);
  final m = misuraFoglio(angoli, largo, alto, _latoMassimo);
  // Il pezzo di foto che serve, già alla misura giusta
  final xs = [for (final p in punti) p.dx.clamp(0, largo)], ys = [for (final p in punti) p.dy.clamp(0, alto)];
  final x0 = max(0, xs.reduce(min).floor() - 2), y0 = max(0, ys.reduce(min).floor() - 2);
  final x1 = min(largo, xs.reduce(max).ceil() + 2), y1 = min(alto, ys.reduce(max).ceil() + 2);
  final w = max(1, ((x1 - x0) * m.scala).round()), h = max(1, ((y1 - y0) * m.scala).round());
  final pezzo = await _suTela(w, h, letta: true, (_, penna) async {
    penna.drawImage(foto, x0, y0, x1 - x0, y1 - y0, 0, 0, w, h);
    return _punti(penna, w, h);
  });
  final p = proiezione(m.largo.toDouble(), m.alto.toDouble(), [
    for (final o in punti) Offset((o.dx - x0) * w / (x1 - x0), (o.dy - y0) * h / (y1 - y0)),
  ]);
  return _suTela(m.largo, m.alto, (tela, penna) async {
    final su = penna.createImageData(m.largo.toJS, m.alto), dentro = su.data.toDart.buffer.asUint8List();
    const allaVolta = 200;
    for (var da = 0; da < m.alto; da += allaVolta) {
      stendi(pezzo, w, h, p, dentro, m.largo, daRiga: da, aRiga: min(m.alto, da + allaVolta));
      await _respiro();
    }
    penna.putImageData(su, 0, 0);
    return _jpeg(tela, .85);
  });
}

/// La foto di uno scontrino: se si trova resta solo lui. Null se il browser non sa aprirla.
Future<FileScelto?> _scontrino(web.File file) => _conLaFoto(file, (foto) async {
  // Tagliarla è un di più: se qualcosa va storto, e su un telefono può essere la memoria, la foto si salva intera
  Foglio? foglio;
  Uint8List? tagliata;
  try {
    foglio = await _cercalo(foto);
    if (foglio.trovato && foglio.angoli != Angoli.interi) tagliata = await _tagliata(foto, foglio.angoli);
  } catch (_) {
    foglio = null;
  }
  final forma = foto.naturalWidth / foto.naturalHeight, intera = await _intera(foto, _latoIntera, .7);
  FileScelto pronta(Uint8List byte, EsitoTaglio esito, Angoli angoli) => FileScelto(
    byte: byte,
    nome: file.name,
    tipo: 'image/jpeg',
    taglio: Taglio(
      esito: esito,
      angoli: angoli,
      intera: intera,
      forma: forma,
      rifai: (nuovi) async {
        final byte = await _conLaFoto(file, (foto) => _tagliata(foto, nuovi)).catchError((_) => null);
        if (byte == null) throw const ErroreFile('Non riesco più ad aprire questa foto: rifalla.');
        return pronta(byte, EsitoTaglio.aMano, nuovi);
      },
    ),
  );
  return pronta(
    tagliata ?? await _intera(foto, _latoMassimo, .8),
    foglio == null || !foglio.trovato
        ? EsitoTaglio.intera
        : foglio.alBordo
        ? EsitoTaglio.alBordo
        : foglio.sicuro < .8
        ? EsitoTaglio.forse
        : EsitoTaglio.bene,
    foglio?.angoli ?? Angoli.interi,
  );
});
