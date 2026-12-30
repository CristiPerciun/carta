import 'dart:math';

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../comune/file.dart';
import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/ritaglio.dart';
import '../comune/tema.dart';
import '../spese/cornice.dart';
import 'parti_scontrino.dart';
import 'scatto.dart';

/// La foto intera, con gli angoli dello scontrino da mettere al posto giusto. È quella del pezzo che si guardava in
/// «Scatta», e finché non si tocca «Fatto» non cambia niente.
class TaglioPage extends ConsumerStatefulWidget {
  const TaglioPage({super.key});

  @override
  ConsumerState<TaglioPage> createState() => _TaglioPageState();
}

class _TaglioPageState extends ConsumerState<TaglioPage> {
  late final int _quale;

  /// Com'è tagliato adesso. Null se la foto non c'è più: la pagina è stata ricaricata, o riaperta con «avanti» del browser.
  late final Taglio? _taglio;

  /// Come lo si sta tagliando.
  late final ValueNotifier<Angoli> _angoli;

  @override
  void initState() {
    super.initState();
    final Scatto(:pezzi, :scelto) = ref.read(scattoProvider);
    _quale = scelto;
    _taglio = pezzi.elementAtOrNull(scelto)?.file.taglio;
    _angoli = ValueNotifier(_taglio?.angoli ?? Angoli.interi);
    if (_taglio == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/scatta');
      });
    }
  }

  @override
  void dispose() {
    _angoli.dispose();
    super.dispose();
  }

  void _esci() => esci(context, '/scatta');

  void _fatto() {
    ref.read(scattoProvider.notifier).ritaglia(_quale, _angoli.value);
    _esci();
  }

  @override
  Widget build(BuildContext context) {
    final taglio = _taglio;
    if (taglio == null) return const Scaffold();
    final testa = Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(header: true, child: SuUnaRiga('Sistema il taglio', stile: Stile.titolo(22))),
            ),
          ),
          PulsanteIcona(Icone.chiudi, etichetta: 'Chiudi', lato: 22, onTap: _esci),
        ],
      ),
    );
    final piede = Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FraseInFondo(
            'Trascina gli angoli su quelli dello scontrino${invioSalva ? ', o spostali con le frecce' : ''}',
          ),
          DuePulsanti(
            Pulsante('Tutta la foto', primario: false, onTap: () => _angoli.value = Angoli.interi),
            Pulsante('Fatto', onTap: _fatto),
            serve: 260,
          ),
        ],
      ),
    );
    final foto = _Foto(taglio, _angoli);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _esci,
        if (invioSalva) ...{
          const SingleActivator(LogicalKeyboardKey.enter): _fatto,
          const SingleActivator(LogicalKeyboardKey.numpadEnter): _fatto,
        },
      },
      child: FocusScope(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: LayoutBuilder(
              // Con il telefono di lato la foto si prende tutta l'altezza, e il resto le sta accanto
              builder: (context, c) => c.maxHeight < 480 && c.maxWidth > c.maxHeight
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: foto),
                        SizedBox(
                          width: min(320, c.maxWidth * .44),
                          child: Column(
                            children: [
                              testa,
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: SingleChildScrollView(child: piede),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Colonna(child: testa),
                        Expanded(child: foto),
                        Colonna(child: piede),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// La foto con sopra il riquadro: quello che resta fuori è velato. Gli angoli si trascinano, o si spostano con le frecce.
class _Foto extends StatefulWidget {
  const _Foto(this.taglio, this.angoli);

  final Taglio taglio;
  final ValueNotifier<Angoli> angoli;

  @override
  State<_Foto> createState() => _FotoState();
}

class _FotoState extends State<_Foto> {
  static const _nomi = ['in alto a sinistra', 'in alto a destra', 'in basso a destra', 'in basso a sinistra'];

  /// Il vuoto intorno alla foto: un angolo sul bordo si prende anche da fuori, e lontano dal margine dello schermo. Lì
  /// iPhone crederebbe che si voglia tornare indietro.
  static const _intorno = EdgeInsets.symmetric(horizontal: 28, vertical: 24);

  /// Quanto lontano da un angolo può cadere il dito, per prenderlo lo stesso.
  static const _presa = 44.0;

  late final _nodi = [for (final nome in _nomi) FocusNode(debugLabel: nome)];

  /// L'angolo che si sta trascinando, dov'era lui e dove si è posato il dito: si muovono insieme, così il dito può stargli
  /// accanto.
  int? _preso;
  Offset _da = Offset.zero, _dito = Offset.zero;

  /// L'angolo che si vede ingrandito: quello che si muove.
  int? _ingrandito;

  @override
  void dispose() {
    for (final n in _nodi) {
      n.dispose();
    }
    super.dispose();
  }

  /// Dove si vedono gli angoli, con la foto in [foto]. Uno che lo scontrino ha fuori dalla foto sta sul bordo, lì vicino.
  List<Offset> _dove(Rect foto) => [
    for (final p in widget.angoli.value.su(foto.width, foto.height))
      Offset(p.dx.clamp(0, foto.width), p.dy.clamp(0, foto.height)) + foto.topLeft,
  ];

  void _porta(int quale, Offset dove, Rect foto) => widget.angoli.value = spostaAngolo(
    widget.angoli.value,
    quale,
    (dove - foto.topLeft).scale(1 / foto.width, 1 / foto.height),
    widget.taglio.forma,
  );

  void _prendi(DragStartDetails d, Rect foto) {
    final angoli = _dove(foto);
    double lontano(int i) => (angoli[i] - d.localPosition).distance;
    final vicino = [0, 1, 2, 3].reduce((a, b) => lontano(b) < lontano(a) ? b : a);
    if (lontano(vicino) > _presa) return;
    _nodi[vicino].requestFocus();
    setState(() {
      _preso = _ingrandito = vicino;
      _da = angoli[vicino];
      _dito = d.localPosition;
    });
  }

  void _lascia() => setState(() => _preso = _ingrandito = null);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final posto = _intorno.deflateSize(c.biggest), forma = widget.taglio.forma;
      final largo = max(1.0, min(posto.width, posto.height * forma));
      final foto = Rect.fromCenter(center: c.biggest.center(Offset.zero), width: largo, height: largo / forma);
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        // Dal punto in cui il dito si posa, e non da quello in cui si capisce che trascina
        dragStartBehavior: DragStartBehavior.down,
        onPanStart: (d) => _prendi(d, foto),
        onPanUpdate: (d) {
          if (_preso case final quale?) _porta(quale, _da + d.localPosition - _dito, foto);
        },
        onPanEnd: (_) => _lascia(),
        onPanCancel: _lascia,
        child: ValueListenableBuilder(
          valueListenable: widget.angoli,
          builder: (context, angoli, _) {
            final vertici = [for (final p in angoli.su(foto.width, foto.height)) p + foto.topLeft], dove = _dove(foto);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fromRect(
                  rect: foto,
                  child: _intera(nome: 'La foto intera'),
                ),
                Positioned.fill(
                  child: CustomPaint(painter: _Riquadro(vertici, foto: foto)),
                ),
                for (final (i, a) in dove.indexed)
                  Positioned.fromRect(
                    rect: Rect.fromCircle(center: a, radius: 24),
                    child: _Angolo(
                      nome: 'Angolo ${_nomi[i]}',
                      nodo: _nodi[i],
                      onSposta: (passo) {
                        setState(() => _ingrandito = i);
                        _porta(i, _dove(foto)[i] + passo, foto);
                      },
                      onLasciato: () {
                        if (_ingrandito == i && _preso == null) _lascia();
                      },
                    ),
                  ),
                if (_ingrandito case final i?) _lente(dove[i], vertici, foto, c.maxWidth),
              ],
            );
          },
        ),
      );
    },
  );

  Widget _intera({String? nome}) => Image.memory(
    widget.taglio.intera,
    fit: BoxFit.fill,
    filterQuality: FilterQuality.medium,
    semanticLabel: nome,
    excludeFromSemantics: nome == null,
  );

  /// Quello che c'è intorno all'angolo [a], ingrandito: il dito lo copre. Sta sopra al dito, e se lassù non c'è posto gli
  /// scivola accanto, verso il mezzo.
  Widget _lente(Offset a, List<Offset> vertici, Rect foto, double larga) {
    const raggio = 60.0, margine = raggio + 4, lontana = raggio + 46, ingrandisce = 2.4;
    final y = max(margine, a.dy - lontana), giu = a.dy - y;
    final x = a.dx + sqrt(max(0, lontana * lontana - giu * giu)) * (a.dx < larga / 2 ? 1 : -1);
    final centro = Offset(x.clamp(margine, max(margine, larga - margine)), y);
    Offset dentro(Offset p) => (p - a) * ingrandisce + const Offset(raggio, raggio);
    return Positioned.fromRect(
      rect: Rect.fromCircle(center: centro, radius: raggio),
      child: IgnorePointer(
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(color: Sistem.riquadro, shape: BoxShape.circle),
          foregroundDecoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Sistem.n000, width: 2),
          ),
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: Rect.fromPoints(dentro(foto.topLeft), dentro(foto.bottomRight)),
                child: _intera(),
              ),
              Positioned.fill(child: CustomPaint(painter: _Riquadro([for (final v in vertici) dentro(v)]))),
            ],
          ),
        ),
      ),
    );
  }
}

/// Uno dei quattro angoli: un anello, che lascia vedere quello che ha sotto. Con le frecce si sposta di un punto, con Maiusc
/// di dieci.
class _Angolo extends StatefulWidget {
  const _Angolo({required this.nome, required this.nodo, required this.onSposta, required this.onLasciato});

  final String nome;
  final FocusNode nodo;
  final ValueChanged<Offset> onSposta;

  /// Il fuoco è passato a qualcos'altro.
  final VoidCallback onLasciato;

  @override
  State<_Angolo> createState() => _AngoloState();
}

class _AngoloState extends State<_Angolo> {
  static const _frecce = [
    (LogicalKeyboardKey.arrowLeft, Offset(-1, 0)),
    (LogicalKeyboardKey.arrowRight, Offset(1, 0)),
    (LogicalKeyboardKey.arrowUp, Offset(0, -1)),
    (LogicalKeyboardKey.arrowDown, Offset(0, 1)),
  ];

  bool _fuoco = false;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: widget.nome,
    child: CallbackShortcuts(
      bindings: {
        for (final (tasto, verso) in _frecce) ...{
          SingleActivator(tasto): () => widget.onSposta(verso),
          SingleActivator(tasto, shift: true): () => widget.onSposta(verso * 10),
        },
      },
      child: FocusableActionDetector(
        focusNode: widget.nodo,
        mouseCursor: SystemMouseCursors.move,
        onShowFocusHighlight: (v) => setState(() => _fuoco = v),
        onFocusChange: (v) {
          if (!v) widget.onLasciato();
        },
        child: CustomPaint(
          painter: _Anello(fuoco: _fuoco),
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );
}

/// Chiaro con un filo scuro intorno: si deve vedere sulla carta e sul tavolo.
class _Anello extends CustomPainter {
  const _Anello({required this.fuoco});

  final bool fuoco;

  @override
  void paint(Canvas canvas, Size size) {
    void giro(double raggio, Color colore, double spesso) => canvas.drawCircle(
      size.center(Offset.zero),
      raggio,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = colore
        ..strokeWidth = spesso,
    );
    giro(12, _scuro, 6);
    giro(12, Sistem.n000, 3);
    if (!fuoco) return;
    giro(19, _scuro, 5);
    giro(19, Sistem.n000, 2);
  }

  @override
  bool shouldRepaint(_Anello prima) => prima.fuoco != fuoco;
}

final _scuro = Sistem.n900.withValues(alpha: .55);

/// I quattro lati. Se si dice dov'è la [foto], vela quello che ne resta fuori.
class _Riquadro extends CustomPainter {
  const _Riquadro(this.vertici, {this.foto});

  final List<Offset> vertici;
  final Rect? foto;

  @override
  void paint(Canvas canvas, Size size) {
    final lati = Path()..addPolygon(vertici, true);
    if (foto case final foto?) {
      canvas
        ..clipRect(foto.inflate(2))
        ..drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(foto)
            ..addPath(lati, Offset.zero),
          Paint()..color = Sistem.n900.withValues(alpha: .62),
        );
    }
    for (final (colore, spesso) in [(_scuro, 4.0), (Sistem.n000, 2.0)]) {
      canvas.drawPath(
        lati,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..color = colore
          ..strokeWidth = spesso,
      );
    }
  }

  @override
  bool shouldRepaint(_Riquadro prima) => prima.vertici != vertici || prima.foto != foto;
}

/// Con l'angolo [quale] in [dove], o fin dove ci si può arrivare: resta dentro la foto, i lati non si incrociano, e nessuno
/// diventa minuscolo. [forma]: quanto la foto è larga rispetto all'altezza.
@visibleForTesting
Angoli spostaAngolo(Angoli angoli, int quale, Offset dove, double forma) {
  final adesso = _distanze(angoli, forma), minima = .05 * max(1, forma);
  // Uno scontrino può essere già più stretto di così: allora non si stringe ancora. Le distanze degli altri tre angoli
  // cambiano di riflesso, un po' anche mentre lo si allarga: basta che non spariscano
  bool vaBene(Angoli nuovi) => _distanze(nuovi, forma).indexed.every((d) {
    final (i, dopo) = d;
    return dopo >= (i ~/ 2 == quale ? min(adesso[i], minima) - 1e-9 : min(adesso[i] * .9, minima / 2));
  });

  Offset dentro(Offset p) => Offset(p.dx.clamp(0, 1), p.dy.clamp(0, 1));
  final da = dentro(angoli.punti[quale]), a = dentro(dove);
  Angoli fino(double quanto) => angoli.con(quale, Offset.lerp(da, a, quanto)!);
  if (vaBene(fino(1))) return fino(1);
  var si = 0.0, no = 1.0;
  for (var volta = 0; volta < 20; volta++) {
    final mezzo = (si + no) / 2;
    vaBene(fino(mezzo)) ? si = mezzo : no = mezzo;
  }
  return fino(si);
}

/// Di ogni angolo, quanto è lontano dai due lati che non tocca, in altezze della foto: due numeri per ognuno, sotto zero se
/// è dalla parte sbagliata. Finché sono tutti sopra i lati non si incrociano, e nessuno è più corto del numero più piccolo.
List<double> _distanze(Angoli angoli, double forma) {
  final punti = angoli.su(forma, 1);
  double distanza(Offset p, Offset da, Offset a) {
    final lato = a - da, o = p - da;
    return (lato.dx * o.dy - lato.dy * o.dx) / lato.distance;
  }

  return [
    for (final (i, p) in punti.indexed)
      for (final k in [i + 1, i + 2]) distanza(p, punti[k % 4], punti[(k + 1) % 4]),
  ];
}
