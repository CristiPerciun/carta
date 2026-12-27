// Accendere e spegnere gli avvisi su un telefono, e tenere aggiornato il server su dove mandarli.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:carta/avvisi/avvisi.dart';
import 'package:carta/avvisi/notifiche.dart';

import '../stato/banco.dart';
import 'finti_avvisi.dart';

/// Un telefono con il suo browser. Riaprendo l'app il browser resta quello.
class ConAvvisi extends Telefono {
  ConAvvisi(super.server, this.browser, {super.deposito})
    : super(inoltre: [notificheProvider.overrideWithValue(browser)]);

  final FinteNotifiche browser;

  /// Come fa l'app appena parte (app.dart).
  void parti() => c.listen(avvisiProvider, (_, _) {});

  AvvisiNotifier get avvisi => c.read(avvisiProvider.notifier);
  StatoAvvisi get stato => c.read(avvisiProvider).stato;

  /// L'app viene chiusa e riaperta.
  ConAvvisi riapri() {
    chiudi();
    return ConAvvisi(server, browser, deposito: deposito)..parti();
  }
}

void provaA(String nome, void Function(FakeAsync async, ServerFinto server, ServerAvvisi avvisi, ConAvvisi t) corpo) =>
    prova(nome, (async, server) {
      final avvisi = ServerAvvisi(server);
      final t = ConAvvisi(server, FinteNotifiche(diario: server.richieste))..parti();
      async.subito();
      server.richieste.clear();
      corpo(async, server, avvisi, t);
    });

void main() {
  provaA('N1 · si accendono: prima il permesso, dentro il tocco, poi il server', (async, server, avvisi, t) {
    expect(t.stato, StatoAvvisi.spenti);
    final fatto = t.avvisi.accendi();
    // iPhone lo permette solo così: niente attese prima
    expect(server.richieste, ['chiede']);
    expect(t.stato, StatoAvvisi.chiede);
    aspetta(async, fatto);
    expect(t.stato, StatoAvvisi.accesi);
    expect(server.richieste, [
      'chiede',
      'GET /avvisi',
      'iscrive',
      'PUT /dispositivi/${avvisi.dispositivi.keys.single}',
    ]);
    expect(avvisi.dispositivi.values.single, {
      'nome': 'iPhone',
      'iscrizione': {
        'endpoint': 'https://consegna.test/1',
        'keys': {'p256dh': 'P1', 'auth': 'A1'},
      },
    });
  });

  provaA('N1 · detto di no, al server non va niente', (async, server, avvisi, t) {
    t.browser.risposta = Permesso.negato;
    aspetta(async, t.avvisi.accendi());
    expect(t.stato, StatoAvvisi.negati);
    expect(server.richieste, ['chiede']);
    // riaccesi dalle impostazioni del telefono: tornando sull'app si vede, e si possono accendere
    t.browser.permesso = Permesso.dato;
    t.risveglio.add(null);
    async.subito();
    expect(t.stato, StatoAvvisi.spenti);
  });

  provaA('N1 · chiusa la domanda senza rispondere, si può richiedere', (async, server, avvisi, t) {
    t.browser.risposta = Permesso.daChiedere;
    aspetta(async, t.avvisi.accendi());
    expect(t.stato, StatoAvvisi.spenti);
    t.browser.risposta = Permesso.dato;
    aspetta(async, t.avvisi.accendi());
    expect(t.stato, StatoAvvisi.accesi);
  });

  provaA('N1 · se il server o chi consegna non risponde lo dice, e si riprova', (async, server, avvisi, t) {
    server.guasto = Guasto.spento;
    aspetta(async, t.avvisi.accendi());
    expect(t.stato, StatoAvvisi.spenti);
    expect(t.c.read(avvisiProvider).errore, startsWith('Il Raspberry non risponde'));
    server.guasto = null;
    t.browser.ferme = true;
    aspetta(async, t.avvisi.accendi());
    expect(t.c.read(avvisiProvider).errore, startsWith('Il servizio che consegna'));
    expect(avvisi.dispositivi, isEmpty);
    t.browser.ferme = false;
    aspetta(async, t.avvisi.accendi());
    expect((t.stato, t.c.read(avvisiProvider).errore), (StatoAvvisi.accesi, null));
    expect(avvisi.dispositivi, hasLength(1));
  });

  for (final (permesso, stato) in [
    (Permesso.soloDallaHome, StatoAvvisi.soloDallaHome),
    (Permesso.impossibile, StatoAvvisi.impossibili),
    (Permesso.negato, StatoAvvisi.negati),
  ]) {
    prova('N1 · dove non si può lo si sa subito: ${permesso.name}', (async, server) {
      ServerAvvisi(server);
      final t = ConAvvisi(server, FinteNotifiche(permesso: permesso))..parti();
      async.subito();
      expect(t.stato, stato);
      expect(server.richieste.where((r) => r.contains('avvisi') || r.contains('dispositivi')), isEmpty);
    });
  }

  provaA('riaprendo l\'app restano accesi, e al server non si rimanda niente di uguale', (async, server, avvisi, t) {
    aspetta(async, t.avvisi.accendi());
    server.richieste.clear();
    final dopo = t.riapri();
    async.subito();
    expect(dopo.stato, StatoAvvisi.accesi);
    expect(server.richieste.where((r) => r.startsWith('PUT')), isEmpty);
  });

  provaA('se il browser ha cambiato indirizzo, al prossimo avvio il server lo sa', (async, server, avvisi, t) {
    aspetta(async, t.avvisi.accendi());
    final id = avvisi.dispositivi.keys.single;
    t.browser.cambiaIndirizzo();
    var dopo = t.riapri();
    async.subito();
    expect(avvisi.dispositivi.keys, [id], reason: 'lo stesso telefono');
    expect(avvisi.dispositivi[id]!['iscrizione'], t.browser.iscrizione);

    // il browser l'ha buttato via, oppure il server ha una chiave nuova: se ne fa un altro
    for (final cosa in <void Function()>[() => t.browser.iscrizione = null, () => avvisi.chiave = 'chiave-due']) {
      final prima = avvisi.dispositivi[id]!['iscrizione'];
      cosa();
      dopo = dopo.riapri();
      async.subito();
      expect(avvisi.dispositivi[id]!['iscrizione'], allOf(t.browser.iscrizione, isNot(prima)));
    }
  });

  provaA('N7 · se il server l\'ha tolto dall\'elenco, al prossimo avvio ne ha uno nuovo', (async, server, avvisi, t) {
    aspetta(async, t.avvisi.accendi());
    final id = avvisi.dispositivi.keys.single;
    avvisi.dispositivi.clear();
    t.riapri();
    async.subito();
    expect(avvisi.dispositivi.keys, [id]);
    expect((avvisi.dispositivi[id]!['iscrizione'] as Map)['endpoint'], 'https://consegna.test/2');
  });

  provaA('N1 · mentre il telefono chiede, tornare sull\'app non confonde niente', (async, server, avvisi, t) {
    server.viaggio = const Duration(milliseconds: 100);
    final visti = <StatoAvvisi>[];
    t.c.listen(avvisiProvider, (_, a) => visti.add(a.stato));
    final fatto = t.avvisi.accendi();
    t.risveglio.add(null); // la domanda del telefono fa andare e venire la pagina
    async.subito();
    t.risveglio.add(null);
    aspetta(async, fatto);
    expect(visti, [StatoAvvisi.chiede, StatoAvvisi.accende, StatoAvvisi.accesi]);
  });

  provaA('se all\'avvio manca la rete si riprova a quello dopo', (async, server, avvisi, t) {
    aspetta(async, t.avvisi.accendi());
    t.browser.cambiaIndirizzo();
    server.guasto = Guasto.spento;
    final senza = t.riapri();
    async.subito();
    expect(senza.stato, StatoAvvisi.accesi);
    server.guasto = null;
    senza.riapri();
    async.subito();
    expect(avvisi.dispositivi.values.single['iscrizione'], t.browser.iscrizione);
  });

  provaA('spegnendoli il server lo toglie, e riaccendendoli il telefono è lo stesso', (async, server, avvisi, t) {
    aspetta(async, t.avvisi.accendi());
    final id = avvisi.dispositivi.keys.single;
    aspetta(async, t.avvisi.spegni());
    async.subito();
    expect((t.stato, t.browser.iscrizione), (StatoAvvisi.spenti, null));
    expect(avvisi.dispositivi, isEmpty);
    final dopo = t.riapri();
    async.subito();
    expect(dopo.stato, StatoAvvisi.spenti);
    aspetta(async, dopo.avvisi.accendi());
    expect(avvisi.dispositivi.keys, [id]);
  });

  provaA('si spengono anche senza rete: a quell\'indirizzo non arriva più niente', (async, server, avvisi, t) {
    aspetta(async, t.avvisi.accendi());
    server.guasto = Guasto.muto;
    aspetta(async, t.avvisi.spegni());
    expect((t.stato, t.browser.iscrizione), (StatoAvvisi.spenti, null));
    async.secondi(30); // la richiesta senza risposta non lancia niente
  });

  provaA('uscendo dall\'account il server lo toglie prima di chiudere l\'accesso', (async, server, avvisi, t) {
    aspetta(async, t.avvisi.accendi());
    final id = avvisi.dispositivi.keys.single;
    server.richieste.clear();
    // come fa «Esci» nel Profilo
    aspetta(async, t.avvisi.spegni().then((_) => t.c.read(sessioneProvider.notifier).esci()));
    async.subito();
    expect(avvisi.dispositivi, isEmpty);
    expect(server.richieste, ['disiscrive', 'DELETE /dispositivi/$id', 'POST /casa/logout']);
    // il codice del telefono resta, il resto no
    expect(t.deposito.voci.keys, ['dispositivo']);
    expect(t.deposito.voci['dispositivo'], allOf(contains(id), isNot(contains(email))));
  });

  provaA('se la sessione scade restano accesi, e rientrando non cambia niente', (async, server, avvisi, t) {
    aspetta(async, t.avvisi.accendi());
    final id = avvisi.dispositivi.keys.single;
    aspetta(async, t.c.read(sessioneProvider.notifier).scaduta('chiave-1'));
    async.subito();
    aspetta(async, t.c.read(sessioneProvider.notifier).entra(email, 'giusta'));
    async.subito();
    expect(t.stato, StatoAvvisi.accesi);
    expect(avvisi.dispositivi.keys, [id]);
  });

  provaA('a chi entra dopo con un altro account non compaiono quelli del primo', (async, server, avvisi, t) {
    server.ammessi = {email, altraEmail};
    aspetta(async, t.avvisi.accendi());
    aspetta(async, t.c.read(sessioneProvider.notifier).scaduta('chiave-1'));
    aspetta(async, t.c.read(sessioneProvider.notifier).entra(altraEmail, 'giusta'));
    async.subito();
    expect((t.stato, t.browser.iscrizione), (StatoAvvisi.spenti, null));
  });

  provaA('N1 · tolto il permesso dalle impostazioni, tornando sull\'app lo si vede; e ridato, riprendono', (
    async,
    server,
    avvisi,
    t,
  ) {
    aspetta(async, t.avvisi.accendi());
    t.browser
      ..permesso = Permesso.negato
      ..iscrizione = null; // con il permesso il browser butta via anche l'indirizzo
    t.risveglio.add(null);
    async.subito();
    expect(t.stato, StatoAvvisi.negati);
    t.browser.permesso = Permesso.dato;
    t.risveglio.add(null);
    async.subito();
    expect(t.stato, StatoAvvisi.accesi);
    expect(avvisi.dispositivi.values.single['iscrizione'], t.browser.iscrizione);
  });

  group('l\'avviso di prova', () {
    provaA('parte', (async, server, avvisi, t) {
      aspetta(async, t.avvisi.accendi());
      expect(aspetta(async, t.avvisi.prova()), isTrue);
    });

    provaA('se il server aveva perso il telefono, o l\'indirizzo è morto, si rimette a posto da solo', (
      async,
      server,
      avvisi,
      t,
    ) {
      aspetta(async, t.avvisi.accendi());
      avvisi.dispositivi.clear();
      expect(aspetta(async, t.avvisi.prova()), isTrue);
      avvisi.morti.add('https://consegna.test/2');
      expect(aspetta(async, t.avvisi.prova()), isTrue);
      expect(avvisi.dispositivi.values.single['iscrizione'], t.browser.iscrizione);
    });

    provaA('se non parte nemmeno così lo dice, senza insistere', (async, server, avvisi, t) {
      aspetta(async, t.avvisi.accendi());
      avvisi.morti.addAll([for (var i = 1; i < 9; i++) 'https://consegna.test/$i']);
      server.richieste.clear();
      expect(aspetta(async, t.avvisi.prova()), isFalse);
      expect(server.richieste.where((r) => r.startsWith('POST')), hasLength(2));
    });

    provaA('senza rete dice che manca la rete', (async, server, avvisi, t) {
      aspetta(async, t.avvisi.accendi());
      server.guasto = Guasto.spento;
      expect(() => aspetta(async, t.avvisi.prova()), throwsA(isA<ErroreRete>()));
      expect(t.browser.iscrizione, isNotNull, reason: 'non è un motivo per rifare tutto');
    });
  });

  prova('una voce rovinata sul telefono non impedisce di aprire l\'app', (async, server) {
    ServerAvvisi(server);
    final deposito = DepositoCapriccioso()..voci['dispositivo'] = '{';
    final t = ConAvvisi(server, FinteNotifiche(), deposito: deposito)..parti();
    async.subito();
    expect(t.stato, StatoAvvisi.spenti);
  });
}
