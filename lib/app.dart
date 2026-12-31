// L'app: gli indirizzi delle pagine, la porta d'ingresso e la barra in basso.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'accesso/accesso_page.dart';
import 'accesso/sessione.dart';
import 'anno/anno_page.dart';
import 'anno/categoria_page.dart';
import 'avvisi/avvisi.dart';
import 'cerca/cerca_page.dart';
import 'comune/giorno.dart';
import 'comune/icone.dart';
import 'comune/parti.dart';
import 'comune/tema.dart';
import 'garanzie/bozza_garanzia.dart';
import 'garanzie/garanzia_page.dart';
import 'garanzie/garanzie_page.dart';
import 'garanzie/scrivi_page.dart';
import 'mese/mese_page.dart';
import 'progetti/progetti_page.dart';
import 'progetti/progetto_page.dart';
import 'ricorrenti/ricorrenti_page.dart';
import 'ricorrenti/voce_page.dart';
import 'scontrini/bozza_scontrino.dart';
import 'scontrini/coda_foto.dart';
import 'scontrini/controlla_page.dart';
import 'scontrini/dati_page.dart';
import 'scontrini/foto_page.dart';
import 'scontrini/scatta_page.dart';
import 'scontrini/scatto.dart';
import 'scontrini/scheda_page.dart';
import 'scontrini/spesa_page.dart';
import 'scontrini/taglio_page.dart';
import 'spese/cornice.dart';
import 'spese/correggi_page.dart';
import 'spese/documento_page.dart';
import 'spese/elenco_page.dart';
import 'spese/nuova_page.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  /// Si entra o si esce: gli indirizzi si riguardano da capo.
  final _entratoUscito = ValueNotifier(0);
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    // Anche la pagina aperta sopra un'altra sta nell'indirizzo: ricaricandola la si ritrova
    GoRouter.optionURLReflectsImperativeAPIs = true;
    _router = GoRouter(
      routes: _pagine,
      redirect: _porta,
      refreshListenable: _entratoUscito,
      errorPageBuilder: (context, state) => _ferma(state, const _NonEsiste()),
    );
    ref.listenManual(sessioneProvider.select((s) => s.value == null), (_, _) => _entratoUscito.value++);
    // Gli avvisi di questo telefono si ricontrollano a ogni avvio e a ogni accesso
    ref.listenManual(avvisiProvider, (_, _) {});
    // Le foto in attesa partono da qualunque pagina si apra, anche toccando un avviso
    ref.listenManual(codaFotoProvider, (_, _) {});
  }

  @override
  void dispose() {
    _router.dispose();
    _entratoUscito.dispose();
    super.dispose();
  }

  /// Chi non è entrato va all'accesso, e poi dove stava andando.
  String? _porta(BuildContext context, GoRouterState stato) {
    final fuori = ref.read(sessioneProvider).value == null;
    final accesso = stato.matchedLocation == '/accesso';
    if (!fuori) return accesso ? _verso(stato.uri.queryParameters['da']) : null;
    if (accesso) return null;
    // Se l'accesso scade a pagina aperta, quella che si vede può essere sopra quella che dice [stato]
    final aperta = _router.routerDelegate.currentConfiguration.isNotEmpty ? _router.state.uri : stato.uri;
    final da = aperta.path == '/accesso' ? stato.uri : aperta;
    return Uri(path: '/accesso', queryParameters: da.path == '/' ? null : {'da': '$da'}).toString();
  }

  static String _verso(String? da) => da != null && da.startsWith('/') && !da.startsWith('/accesso') ? da : '/';

  @override
  Widget build(BuildContext context) {
    // Finché non si sa se qualcuno è entrato non si va da nessuna parte: è un attimo, e resta il fondo dell'app
    final siSa = ref.watch(sessioneProvider.select((s) => s.hasValue || s.hasError));
    return MaterialApp.router(
      title: 'Carta',
      debugShowCheckedModeBanner: false,
      theme: temaScuro(),
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: _router,
      builder: (context, pagina) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.5,
        child: IconePronte(child: siSa ? pagina! : const ColoredBox(color: Sistem.fondo)),
      ),
    );
  }
}

// ---------------------------------------------------------------------- gli indirizzi

/// 2027-01
const _formaMese = r'\d{4}-(?:0[1-9]|1[0-2])', _mese = ':mese($_formaMese)';

/// 2027
const _anno = r':anno(20\d{2})';

/// Un codice fatto dal telefono o dal server.
const _id = r':id([A-Za-z0-9_-]{1,64})', _file = r':file([A-Za-z0-9_-]{1,64})';

final _pagine = [
  StatefulShellRoute.indexedStack(
    pageBuilder: (context, state, telaio) => _ferma(state, _Telaio(telaio)),
    branches: [
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (context, state) => _ferma(
              state,
              MesePage(
                appena: switch (state.extra) {
                  final String id => id,
                  _ => null,
                },
              ),
            ),
            routes: [
              GoRoute(
                path: 'spese/$_mese',
                // La stessa pagina per tutti i mesi: con le frecce cambiano le spese, non il filtro scelto
                pageBuilder: (context, state) => NoTransitionPage(
                  key: const ValueKey('spese'),
                  child: ElencoPage(mese: AnnoMese.da(state.pathParameters['mese']!)),
                ),
              ),
              GoRoute(path: 'anno', pageBuilder: _annoPage),
              GoRoute(
                path: 'anno/$_anno',
                pageBuilder: _annoPage,
                routes: [
                  GoRoute(
                    path: _id,
                    pageBuilder: (context, state) => _ferma(
                      state,
                      CategoriaPage((anno: int.parse(state.pathParameters['anno']!), id: state.pathParameters['id']!)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      StatefulShellBranch(
        routes: [
          GoRoute(
            path: '/progetti',
            pageBuilder: (context, state) => _ferma(state, const ProgettiPage()),
            routes: [
              GoRoute(
                path: _id,
                pageBuilder: (context, state) => _ferma(state, ProgettoPage(id: state.pathParameters['id']!)),
              ),
            ],
          ),
          GoRoute(path: '/garanzie', pageBuilder: (context, state) => _ferma(state, const GaranziePage())),
        ],
      ),
      _ramo('/ricorrenti', const RicorrentiPage()),
      _ramo('/cerca', const CercaPage()),
    ],
  ),
  GoRoute(
    path: '/nuova',
    pageBuilder: (context, state) => _sale(context, state, NuovaPage(progetto: state.uri.queryParameters['progetto'])),
    onExit: (context, state) => lasciaBozza(context),
  ),
  GoRoute(
    path: '/spesa/$_mese/:id',
    pageBuilder: (context, state) => _sale(
      context,
      state,
      CorreggiPage(mese: AnnoMese.da(state.pathParameters['mese']!), id: state.pathParameters['id']!),
    ),
    onExit: (context, state) => lasciaBozza(context),
  ),
  GoRoute(
    path: '/spesa/$_mese/:id/file/$_file',
    pageBuilder: (context, state) => _sale(
      context,
      state,
      DocumentoPage.spesa(
        AnnoMese.da(state.pathParameters['mese']!),
        state.pathParameters['id']!,
        state.pathParameters['file']!,
      ),
    ),
  ),
  GoRoute(
    path: '/ricorrenti/nuova',
    pageBuilder: (context, state) => _sale(context, state, const VocePage()),
    onExit: (context, state) => lasciaVoce(context),
  ),
  GoRoute(
    path: '/ricorrenti/$_id',
    pageBuilder: (context, state) => _sale(context, state, VocePage(id: state.pathParameters['id'])),
    onExit: (context, state) => lasciaVoce(context),
  ),
  // Una garanzia si apre da tante parti: l'elenco, una spesa, la ricerca, un avviso. Sta sopra, e chiudendola si torna lì
  GoRoute(
    path: '/garanzie/nuova',
    pageBuilder: (context, state) {
      final q = state.uri.queryParameters, mese = q['mese'];
      return _sale(
        context,
        state,
        ScriviGaranziaPage(
          scontrino: q['scontrino'],
          spesa: q['spesa'],
          mese: mese == null || !RegExp('^$_formaMese\$').hasMatch(mese) ? null : AnnoMese.da(mese),
        ),
      );
    },
    onExit: (context, state) => lasciaGaranzia(context),
  ),
  GoRoute(
    path: '/garanzie/$_id',
    pageBuilder: (context, state) => _sale(context, state, GaranziaPage(id: state.pathParameters['id']!)),
  ),
  GoRoute(
    path: '/garanzie/$_id/modifica',
    pageBuilder: (context, state) => _sale(context, state, ScriviGaranziaPage(id: state.pathParameters['id'])),
    onExit: (context, state) => lasciaGaranzia(context),
  ),
  GoRoute(
    path: '/garanzie/$_id/file/$_file',
    pageBuilder: (context, state) =>
        _sale(context, state, DocumentoPage.garanzia(state.pathParameters['id']!, state.pathParameters['file']!)),
  ),
  GoRoute(
    path: '/scatta',
    pageBuilder: (context, state) => _sale(context, state, const ScattaPage()),
    onExit: (context, state) => lasciaScatto(context),
  ),
  GoRoute(
    path: '/scatta/taglio',
    pageBuilder: (context, state) => _sale(context, state, const TaglioPage()),
    onExit: _senzaTraccia,
  ),
  _scontrino('', (id, _) => ControllaPage(id: id), lascia: lasciaControlla),
  _scontrino('/dati', (id, _) => DatiPage(id: id)),
  _scontrino(
    '/spesa',
    (id, q) => SpesaPage(
      id: id,
      trovate: {for (final r in (q['righe'] ?? '').split(',')) ?int.tryParse(r)},
      cercavi: q['cercavi'] ?? '',
      reso: q['reso'],
    ),
  ),
  _scontrino('/cassa', (id, _) => SchedaPage(id: id)),
  _scontrino('/foto', (id, _) => FotoPage(id: id)),
  GoRoute(
    path: '/scontrino/$_id/file/$_file',
    pageBuilder: (context, state) =>
        _sale(context, state, DocumentoPage.scontrino(state.pathParameters['id']!, state.pathParameters['file']!)),
  ),
  GoRoute(path: '/accesso', pageBuilder: (context, state) => _ferma(state, const AccessoPage()), onExit: _senzaTraccia),
];

/// Nella storia del browser lascia il posto alla pagina dopo: una volta chiusa, con «indietro» non si torna qui.
bool _senzaTraccia(BuildContext context, GoRouterState state) {
  Router.neglect(context, () {});
  return true;
}

/// La stessa pagina per tutti gli anni: toccandone uno cambiano le cifre, e le barre passano da un colore all'altro.
Page<void> _annoPage(BuildContext context, GoRouterState state) => NoTransitionPage(
  key: const ValueKey('anno'),
  child: AnnoPage(anno: int.tryParse(state.pathParameters['anno'] ?? '')),
);

StatefulShellBranch _ramo(String indirizzo, Widget pagina) => StatefulShellBranch(
  routes: [GoRoute(path: indirizzo, pageBuilder: (context, state) => _ferma(state, pagina))],
);

/// Le pagine di uno scontrino: `/scontrino/id`, e sotto `/spesa`, `/cassa`, `/foto`.
/// [lascia] chiede prima di buttare via quello che è scritto: solo da lì si vedono anche «indietro» del browser e il gesto
/// dal bordo di iPhone.
GoRoute _scontrino(
  String dopo,
  Widget Function(String id, Map<String, String> domanda) pagina, {
  Future<bool> Function(BuildContext context, String id)? lascia,
}) => GoRoute(
  path: '/scontrino/$_id$dopo',
  pageBuilder: (context, state) =>
      _sale(context, state, pagina(state.pathParameters['id']!, state.uri.queryParameters)),
  onExit: lascia == null ? null : (context, state) => lascia(context, state.pathParameters['id']!),
);

Page<void> _ferma(GoRouterState state, Widget pagina) => NoTransitionPage(key: state.pageKey, child: pagina);

/// Compare sopra quella che c'è, salendo appena; chiudendola se ne va allo stesso modo.
Page<void> _sale(BuildContext context, GoRouterState state, Widget pagina) => CustomTransitionPage(
  key: state.pageKey,
  transitionDuration: durata(context, Sistem.normale),
  reverseTransitionDuration: durata(context, Sistem.normale),
  transitionsBuilder: (context, va, _, child) {
    final curva = va.drive(CurveTween(curve: Sistem.curva));
    return FadeTransition(
      opacity: curva,
      child: AnimatedBuilder(
        animation: curva,
        builder: (context, child) => Transform.translate(offset: Offset(0, 8 * (1 - curva.value)), child: child),
        child: child,
      ),
    );
  },
  child: pagina,
);

// ---------------------------------------------------------------------- la barra

/// Le pagine con la barra in basso. Ognuna resta com'era quando si passa a un'altra.
class _Telaio extends StatelessWidget {
  const _Telaio(this.pagine);

  final StatefulNavigationShell pagine;

  @override
  Widget build(BuildContext context) {
    Widget voce(Icone icona, String nome, int posto) => _Voce(
      icona,
      nome: nome,
      scelta: posto == pagine.currentIndex,
      // Toccando quella dove si è già si torna alla sua prima pagina
      onTap: () => pagine.goBranch(posto, initialLocation: posto == pagine.currentIndex),
    );
    return Scaffold(
      body: pagine,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: Sistem.fondo,
          border: Border(top: BorderSide(color: Sistem.bordo)),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 18),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 0),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: Colonna.larghezza),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    voce(Icone.mese, 'Mese', 0),
                    voce(Icone.martello, 'Progetti', 1),
                    _Voce(Icone.piu, nome: 'Nuova spesa', lato: 24, onTap: () => context.push('/nuova')),
                    voce(Icone.ricorrente, 'Ricorrenti', 2),
                    voce(Icone.cerca, 'Cerca', 3),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Voce extends StatelessWidget {
  const _Voce(this.icona, {required this.nome, required this.onTap, this.scelta, this.lato = 22});

  final Icone icona;
  final String nome;
  final VoidCallback onTap;

  /// Null per «Nuova spesa», che non è un posto dove si sta.
  final bool? scelta;
  final double lato;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: nome,
    child: Premibile(
      onTap: onTap,
      etichetta: nome,
      selezionato: scelta,
      fondo: scelta == true ? Sistem.riquadro : Colors.transparent,
      raggio: 999,
      child: SizedBox(
        width: 56,
        height: 44,
        child: Center(
          child: Icona(icona, lato: lato, colore: scelta == true ? Sistem.forte : Sistem.tenue),
        ),
      ),
    ),
  );
}

// ---------------------------------------------------------------------- le pagine che non ci sono

class _NonEsiste extends StatelessWidget {
  const _NonEsiste();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Colonna(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Messaggio(
            titolo: "Questa pagina non c'è",
            testo: "L'indirizzo è sbagliato, oppure è di una versione più vecchia.",
            azione: 'Vai al mese',
            onAzione: () => context.go('/'),
          ),
        ),
      ),
    ),
  );
}
