// L'app: gli indirizzi delle pagine, la porta d'ingresso e la barra in basso.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'accesso/accesso_page.dart';
import 'accesso/sessione.dart';
import 'comune/giorno.dart';
import 'comune/icone.dart';
import 'comune/parti.dart';
import 'comune/tema.dart';
import 'mese/mese_page.dart';
import 'spese/cornice.dart';
import 'spese/correggi_page.dart';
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
      title: 'Quaderno',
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
const _mese = r':mese(\d{4}-(?:0[1-9]|1[0-2]))';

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
            ],
          ),
        ],
      ),
      _arrivera(
        '/progetti',
        'Progetti',
        'Qui vedrai i lavori di casa: il budget, quanto hai speso e quanto resta, con le spese di ognuno.',
      ),
      _arrivera(
        '/ricorrenti',
        'Ricorrenti',
        "Qui vedrai bollette e abbonamenti: le prossime date, quanto costano al mese e all'anno, quando disdire.",
      ),
      _arrivera('/cerca', 'Cerca', 'Qui troverai una spesa dal negozio, dal periodo, o da quello che hai comprato.'),
    ],
  ),
  GoRoute(
    path: '/nuova',
    pageBuilder: (context, state) => _sale(context, state, const NuovaPage()),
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
    path: '/accesso',
    pageBuilder: (context, state) => _ferma(state, const AccessoPage()),
    // Nella storia del browser lascia il posto alla pagina dopo: una volta entrati, con «indietro» non si torna qui
    onExit: (context, state) {
      Router.neglect(context, () {});
      return true;
    },
  ),
];

StatefulShellBranch _arrivera(String indirizzo, String titolo, String frase) => StatefulShellBranch(
  routes: [
    GoRoute(
      path: indirizzo,
      pageBuilder: (context, state) => _ferma(state, _Arrivera(titolo: titolo, frase: frase)),
    ),
  ],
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

/// Il posto di una pagina che arriva con i prossimi passi.
class _Arrivera extends StatelessWidget {
  const _Arrivera({required this.titolo, required this.frase});

  final String titolo, frase;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: SingleChildScrollView(
      child: Colonna(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Testata(titolo: titolo, sotto: 'non ancora pronta', azioni: const []),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Text(frase, style: Stile.testo(16, colore: Sistem.medio)),
            ),
          ],
        ),
      ),
    ),
  );
}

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
