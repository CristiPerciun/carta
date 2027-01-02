// L'app intera sopra un server finto con i suoi scontrini, per le prove delle pagine. Con CARTA_FOTO=cartella lasciano lì
// una foto di quello che hanno visto.
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:carta/comune/deposito.dart';
import 'package:carta/comune/deposito_altrove.dart';
import 'package:carta/comune/giorno.dart';
import 'package:carta/comune/file.dart';
import 'package:carta/comune/condividi.dart';
import 'package:carta/comune/rete.dart';
import 'package:carta/comune/ritaglio.dart';
import 'package:carta/mese/mese.dart';
import 'package:carta/scontrini/schermo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../schermate/attrezzi.dart';
import 'server_scontrini.dart';

export 'package:flutter_riverpod/flutter_riverpod.dart';

export '../schermate/attrezzi.dart' hide spesa;
export 'server_scontrini.dart' hide scontrino;

/// «Ho reso qualcosa», e il negozio non ha dato niente da fotografare: gli articoli si scelgono a mano.
Future<void> rendeAMano(WidgetTester tester, [String tasto = 'Ho reso qualcosa']) async {
  await tocca(tester, find.text(tasto));
  await tocca(tester, find.text("Non ce l'ho, scelgo gli articoli"));
}

/// Il telefono non ha più spazio, finché non lo si dice.
class DepositoPieno extends DepositoMemoria {
  var pieno = true;

  @override
  Future<void> cambia(Iterable<String> chiavi, Map<String, String?> Function(Map<String, String> voci) come) async =>
      pieno ? throw const ErroreDeposito() : super.cambia(chiavi, come);
}

/// Quello che un'app con gli scontrini tocca fuori da sé: il server, il telefono, la fotocamera.
class Fuori {
  final server = ServerScontrini();
  final DepositoMemoria deposito = DepositoMemoria();

  /// Quello che dà la fotocamera o la scelta dei file, uno alla volta. Null: annullata. Un errore: il file non va.
  final scelte = <Object?>[];

  /// «fotocamera» o «file», ogni volta che si è aperta una delle due.
  final aperte = <String>[];
  final condivisi = <String>[];
  final schermo = <bool>[];

  Future<ProviderContainer> apre(
    WidgetTester tester,
    String indirizzo, {
    AsyncValue<VistaMese>? mese,
    Map<AnnoMese, AsyncValue<VistaMese>> altri = const {},
    FintaSessione? sessione,
    FintaCoda? coda,
    DateTime? giornoDiOggi,
  }) => apri(
    tester,
    giornoDiOggi: giornoDiOggi,
    indirizzo: indirizzo,
    mese: mese,
    altri: altri,
    sessione: sessione,
    coda: coda,
    inoltre: [
      clientProvider.overrideWithValue(server.client),
      depositoProvider.overrideWithValue(deposito),
      schermoAccesoProvider.overrideWithValue(schermo.add),
      condividiProvider.overrideWithValue((byte, nome, tipo) async => condivisi.add('$nome $tipo ${byte.length}')),
      prendiFileProvider.overrideWithValue(({
        bool fotocamera = false,
        int massimo = pesoMassimo,
        bool scontrino = false,
      }) async {
        aperte.add(fotocamera ? 'fotocamera' : 'file');
        final scelta = scelte.isEmpty ? null : scelte.removeAt(0);
        if (scelta is ErroreFile) throw scelta;
        final file = scelta as FileScelto?;
        // Come quella vera: si taglia solo se si dice che è uno scontrino
        return file == null || scontrino ? file : FileScelto(byte: file.byte, nome: file.nome, tipo: file.tipo);
      }),
    ],
  );

  /// Lo scontrino [s] c'è già sul server, con la sua foto.
  void metti(Json s) {
    server.scontrini[s['id'] as String] = s;
    for (final f in s['foto'] as List<dynamic>) {
      server.file[(f as Json)['id'] as String] = (fotoFinta, f['tipo'] as String);
    }
    for (final x in s['spese'] as List<dynamic>) {
      server.spese[(x as Json)['id'] as String] = x;
    }
  }
}

/// Lo scontrino dei disegni già confermato, con la sua spesa nel Bagno.
Json confermato([String id = 'tecnomat', Json campi = const {}]) {
  final articoli = [
    articolo(1, 'Colla piastrelle C2, 25 kg', 2980, quantita: 2000),
    articolo(2, 'Profilo acciaio 2,7 m', 2200),
    articolo(3, 'Silicone sanitario', 1290, quantita: 2000),
    articolo(4, 'Fugante grigio, 5 kg', 1150),
    articolo(5, 'Secchio 12 l', 490),
    articolo(6, 'Crocette 2 mm', 320),
  ];
  return tecnomat(id, {
    'stato': 'confermato',
    'articoli': [
      for (final a in articoli) {...a, 'spesa': 'spesa-$id'},
    ],
    'controlli': <Json>[],
    'spese': [spesaDi(id)],
    ...campi,
  });
}

Json spesaDi(String scontrino, {String? id, int importo = 8430, String? progetto = 'bagno', String? rimborsoDi}) => {
  'id': id ?? 'spesa-$scontrino',
  'importo': importo,
  'data': '2027-01-16',
  'descrizione': 'Tecnomat',
  'categoria': 'casa',
  'ambito': 'casa',
  'pagamento': 'carta',
  'progetto': progetto,
  'scontrino': scontrino,
  'rimborso_di': rimborsoDi,
  'detrazione': false,
  'nota': '',
  'modificata': 1800000000000,
};

/// Uno scontrino disegnato, già tagliato: carta chiara, scritte nere. E la foto da cui viene: storto, su un tavolo di legno.
/// Le prepara [preparaFoto], una volta sola.
late final Uint8List fotoFinta, fotoIntera;

/// Dove sta lo scontrino nella foto intera.
final angoliVeri = Angoli([
  for (final (x, y) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)]) _nellaFoto(x * _largo / 2, y * _alto / 2),
]);

/// Un punto dello scontrino, contando dal suo centro.
Offset _nellaFoto(double x, double y) => Offset(
  .5 + (x * cos(_storto) - y * sin(_storto)) * _scala / _fotoLarga,
  .5 + (x * sin(_storto) + y * cos(_storto)) * _scala / _fotoAlta,
);

const _largo = 420.0, _alto = 912.0, _fotoLarga = 900.0, _fotoAlta = 1200.0, _scala = 1.02, _storto = 5 * pi / 180;

Future<void> preparaFoto() async {
  final scontrino = _scontrino();
  fotoFinta = await _png(scontrino, _largo, _alto);
  final disegno = ui.PictureRecorder(), tela = Canvas(disegno)..drawColor(const Color(0xFF7A573A), BlendMode.src);
  for (var y = 0.0; y < _fotoAlta; y += 9) {
    tela.drawLine(
      Offset(0, y),
      Offset(_fotoLarga, y + 14 * sin(y)),
      Paint()
        ..color = Color.fromRGBO(50, 30, 16, .12 + .1 * sin(y * 7))
        ..strokeWidth = 5,
    );
  }
  tela
    ..translate(_fotoLarga / 2, _fotoAlta / 2)
    ..rotate(_storto)
    ..scale(_scala)
    ..translate(-_largo / 2, -_alto / 2)
    ..drawRect(
      const Rect.fromLTWH(6, 8, _largo, _alto),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    )
    ..drawPicture(scontrino);
  fotoIntera = await _png(disegno.endRecording(), _fotoLarga, _fotoAlta);
}

Future<Uint8List> _png(ui.Picture disegno, double largo, double alto) async {
  final immagine = await disegno.toImage(largo.round(), alto.round());
  return (await immagine.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

ui.Picture _scontrino() {
  final disegno = ui.PictureRecorder();
  final tela = Canvas(disegno)
    ..drawRect(const Rect.fromLTWH(0, 0, _largo, _alto), Paint()..color = const Color(0xFFF3F0E8));
  var y = 36.0;
  void scrivi(String testo, {double misura = 17, TextAlign dove = TextAlign.left, bool forte = false}) {
    final p = TextPainter(
      text: TextSpan(
        text: testo,
        style: TextStyle(
          fontFamily: 'IBM Plex Mono',
          fontSize: misura,
          color: const Color(0xFF26231F),
          fontWeight: forte ? FontWeight.w500 : FontWeight.w400,
        ),
      ),
      textAlign: dove,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: _largo - 40, maxWidth: _largo - 40);
    p.paint(tela, Offset(20, y));
    y += p.height + 6;
  }

  scrivi('TECNOMAT', misura: 30, dove: TextAlign.center, forte: true);
  scrivi('Via dei Mestieri 12, Bologna', dove: TextAlign.center);
  scrivi('P.IVA 01234567897', dove: TextAlign.center);
  y += 16;
  scrivi('DOCUMENTO COMMERCIALE', dove: TextAlign.center, forte: true);
  scrivi('di vendita o prestazione', dove: TextAlign.center);
  y += 10;
  for (final (nome, importo) in const [
    ('2 x 14,90', ''),
    ('COLLA PIASTR. C2 25KG', '29,80'),
    ('PROFILO ACCIAIO 2,7M', '22,00'),
    ('FUGANTE GRIGIO 5KG', '11,50'),
    ('SECCHIO 12L', '4,90'),
    ('CROCETTE 2MM', '3,20'),
    ('2 x 6,45', ''),
    ('SILICONE SANITARIO', '12,90'),
  ]) {
    scrivi('${nome.padRight(30)}${importo.padLeft(7)}');
  }
  y += 14;
  scrivi('${'TOTALE COMPLESSIVO'.padRight(20)}${'84,30'.padLeft(9)}', misura: 22, forte: true);
  scrivi('${'di cui IVA'.padRight(30)}${'15,20'.padLeft(7)}');
  scrivi('${'Pagamento elettronico'.padRight(30)}${'84,30'.padLeft(7)}');
  y += 14;
  scrivi('16-01-2027 11:42', dove: TextAlign.center);
  scrivi('DOCUMENTO N. 0412-0087', dove: TextAlign.center);
  scrivi('RT 99ABC012345', dove: TextAlign.center);
  y += 10;
  for (var i = 0; i < 9; i++) {
    for (var j = 0; j < 9; j++) {
      if ((i * 7 + j * 3 + i * j) % 3 == 0) {
        tela.drawRect(Rect.fromLTWH(174 + i * 8, y + j * 8, 8, 8), Paint()..color = const Color(0xFF26231F));
      }
    }
  }
  return disegno.endRecording();
}

/// Uno scontrino appena fotografato, tagliato bene.
FileScelto fotoScelta([String nome = 'image.jpg']) => fotoTagliata(EsitoTaglio.bene, nome: nome);

/// Lo stesso, dicendo com'è andata a tagliarlo. [rifai]: che cosa succede a tagliarlo altrove; se manca, ci si riesce.
FileScelto fotoTagliata(
  EsitoTaglio esito, {
  Angoli? angoli,
  String nome = 'image.jpg',
  Future<FileScelto> Function(Angoli angoli)? rifai,
}) => FileScelto(
  byte: esito == EsitoTaglio.intera ? fotoIntera : fotoFinta,
  nome: nome,
  tipo: 'image/jpeg',
  taglio: Taglio(
    esito: esito,
    angoli: angoli ?? (esito == EsitoTaglio.intera ? Angoli.interi : angoliVeri),
    intera: fotoIntera,
    forma: _fotoLarga / _fotoAlta,
    rifai: rifai ?? (nuovi) async => fotoTagliata(EsitoTaglio.aMano, angoli: nuovi, nome: nome),
  ),
);

FileScelto pdfScelto([String nome = 'fattura 12.pdf']) =>
    FileScelto(byte: Uint8List.fromList([37, 80, 68, 70]), nome: nome, tipo: 'application/pdf');

/// Aspetta che sia tutto fermo, foto comprese: aprirne una prende qualche istante vero.
Future<void> conLeFoto(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await assesta(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
  }
  await assesta(tester);
}

/// Scrive nella riga [nome] di una pagina con i campi.
Future<void> scriviIn(WidgetTester tester, String nome, String testo) async {
  final campo = find.byWidgetPredicate((w) => w is Semantics && w.properties.label == nome);
  final dentro = find.descendant(of: campo, matching: find.byType(TextField));
  await tester.ensureVisible(dentro);
  await tester.enterText(dentro, testo);
  await assesta(tester);
}
