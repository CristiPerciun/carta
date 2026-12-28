import 'dart:async';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'file.dart';

/// Quello che manda via la scelta di prima, se è rimasta aperta: i browser più vecchi non dicono quando la si annulla.
void Function()? _lasciaPerdere;

/// Fino a [web.HTMLElement.click] deve succedere tutto subito: iPhone apre la fotocamera solo dentro un tocco.
Future<FileScelto?> prendiFile({bool fotocamera = false, int massimo = pesoMassimo}) {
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
  return scelto.future.then((file) => file == null ? null : prepara(file, massimo: massimo));
}

/// Un PDF resta com'è, una foto diventa un JPEG dritto, piccolo e senza posizione. Che cosa sia lo dice il contenuto, con
/// le stesse regole del server (carta-sv/documenti.py): così un no si sente subito, e non quando la foto è già in viaggio.
Future<FileScelto> prepara(web.File file, {int massimo = pesoMassimo}) async {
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
  final foto = await _foto(file);
  if (foto != null) return FileScelto(byte: foto, nome: file.name, tipo: 'image/jpeg');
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

/// Oltre tanti punti (una foto da 100 megapixel) aprirla potrebbe far chiudere l'app a un telefono.
const _puntiMassimi = 100000000;

/// Null se il browser non sa aprirla. Ridisegnandola il browser la raddrizza, e del file di prima non resta niente: né la
/// posizione, né il modello del telefono.
///
/// La memoria è quella che manca prima, su iPhone: i byte del file non passano mai di qui, la tela è piccola come la foto
/// finita, e appena finito si restituisce tutto senza aspettare che lo faccia il browser.
Future<Uint8List?> _foto(web.File file) async {
  final indirizzo = web.URL.createObjectURL(file);
  final foto = web.HTMLImageElement(), tela = web.HTMLCanvasElement();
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
    final scala = min(1.0, _latoMassimo / max(largo, alto));
    tela
      ..width = max(1, (largo * scala).round())
      ..height = max(1, (alto * scala).round());
    // Sotto ci va il bianco: un JPEG non ha trasparenze, e quello che era trasparente diventerebbe nero
    (tela.getContext('2d')! as web.CanvasRenderingContext2D)
      ..fillStyle = '#fff'.toJS
      ..fillRect(0, 0, tela.width, tela.height)
      ..imageSmoothingQuality = 'high'
      ..drawImage(foto, 0, 0, tela.width, tela.height);
    final pronta = Completer<web.Blob?>();
    tela.toBlob(((web.Blob? b) => pronta.complete(b)).toJS, 'image/jpeg', .8.toJS);
    final blob = await pronta.future;
    if (blob == null) throw const ErroreFile('Non riesco a preparare questa foto: forse il telefono ha poca memoria.');
    return await _byte(blob);
  } finally {
    tela
      ..width = 0
      ..height = 0;
    foto
      ..onload = null
      ..onerror = null
      ..src = '';
    web.URL.revokeObjectURL(indirizzo);
  }
}
