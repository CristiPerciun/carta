import 'package:flutter_test/flutter_test.dart';
import 'package:quaderno_app/profilo/stato_server.dart';

import 'banco.dart';

void main() {
  Sessione? chi(Telefono t) => t.c.read(sessioneProvider).value;
  Future<void> entra(Telefono t, [String con = 'giusta', String chi = email]) =>
      t.c.read(sessioneProvider.notifier).entra(chi, con);
  Matcher errore(TipoErrore tipo, String frase) =>
      throwsA(isA<ErroreRete>().having((e) => (e.tipo, e.messaggio), 'errore', (tipo, frase)));

  prova('entra con l\'account di Casa, e resta entrato anche chiudendo l\'app', (async, server) {
    final t = Telefono(server, entrato: false)..guarda();
    async.subito();
    expect(t.c.read(sessioneProvider), isA<AsyncData<Sessione?>>().having((s) => s.value, 'nessuno', null));
    aspetta(async, entra(t, 'giusta', ' Prova@Esempio.it '));
    expect((chi(t)!.email, chi(t)!.nome), (email, 'Cristian'));
    expect(server.richieste.take(2), ['POST /casa/login', 'GET /avvio']);
    async.subito();
    expect(t.c.read(vistaMeseProvider(gennaio)).hasValue, isTrue);
    final token = chi(t)!.token;
    t.chiudi();
    final dopo = Telefono(server, deposito: t.deposito, entrato: false);
    dopo.c.listen(sessioneProvider, (_, _) {});
    async.subito();
    expect((chi(dopo)!.token, chi(dopo)!.nome), (token, 'Cristian'));
  });

  prova('con la password sbagliata dice perché, e non tiene niente', (async, server) {
    final t = Telefono(server, entrato: false);
    expect(() => aspetta(async, entra(t, 'sbagliata')), errore(TipoErrore.sessione, 'Email o password non corrette'));
    expect(chi(t), isNull);
    expect(t.deposito.voci, isEmpty);
  });

  prova('un account senza profilo si scopre subito, e quell\'accesso non resta aperto', (async, server) {
    server.ammessi = {};
    final t = Telefono(server, entrato: false);
    expect(() => aspetta(async, entra(t)), errore(TipoErrore.nonAmmesso, 'Qui non hai un profilo'));
    async.subito();
    expect(chi(t), isNull);
    expect(t.deposito.voci, isEmpty);
    expect(server.richieste.last, 'POST /casa/logout');
    expect(server.token.keys, ['chiave-1'], reason: 'resta solo quello che c\'era');
  });

  prova('se Quaderno non risponde non si entra a metà', (async, server) {
    final t = Telefono(server, entrato: false);
    server.prossimi.add(Guasto.rotto);
    expect(() => aspetta(async, entra(t)), throwsA(isA<ErroreRete>()));
    expect(chi(t), isNull);
    expect(t.deposito.voci, isEmpty);
    aspetta(async, entra(t));
    expect(chi(t), isNotNull);
  });

  prova('uscendo i dati visti se ne vanno, la coda resta e riparte rientrando', (async, server) {
    server.mettiSpesa(spesa('x', 700));
    final t = Telefono(server)..guarda();
    async.subito();
    server.guasto = Guasto.spento;
    aspetta(async, t.coda.salva(spesa('a', 100)));
    aspetta(async, t.c.read(sessioneProvider.notifier).esci());
    async.subito();
    expect(chi(t), isNull);
    expect(t.deposito.voci.keys, [Chiavi(email).inCoda('a')]);
    expect(t.inCoda, isEmpty, reason: 'non è di chi entrerà dopo');
    async.elapse(const Duration(hours: 1));
    expect(server.spese.keys, ['x']);

    server.guasto = null;
    aspetta(async, entra(t));
    async.subito();
    expect(server.spese.keys, ['x', 'a']);
    expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 800);
  });

  prova('uscendo il server chiude l\'accesso; e si esce anche senza rete', (async, server) {
    final t = Telefono(server)..guarda();
    async.subito();
    aspetta(async, t.c.read(sessioneProvider.notifier).esci());
    async.subito();
    expect(server.token, isEmpty);
    aspetta(async, entra(t));
    server.guasto = Guasto.spento;
    aspetta(async, t.c.read(sessioneProvider.notifier).esci());
    async.subito();
    expect(chi(t), isNull);
    expect(t.deposito.voci, isEmpty);
  });

  prova('una lettura ancora in viaggio non riscrive i dati di chi è uscito', (async, server) {
    final t = Telefono(server)..guarda();
    async.subito();
    server.viaggio = const Duration(seconds: 1);
    t.risveglio.add(null);
    async.subito();
    aspetta(async, t.c.read(sessioneProvider.notifier).esci());
    async.secondi(10);
    expect(t.deposito.voci, isEmpty);
  });

  prova('due account sullo stesso telefono non si vedono', (async, server) {
    server
      ..ammessi = {email, altraEmail}
      ..mettiSpesa(spesa('x', 700));
    final t = Telefono(server)..guarda();
    async.subito();
    server.guasto = Guasto.spento;
    aspetta(async, t.coda.salva(spesa('a', 100)));
    server.guasto = null;
    server.token.clear(); // la sessione del primo finisce, senza che lui esca
    t.risveglio.add(null);
    async.subito();
    expect(chi(t), isNull);
    aspetta(async, entra(t, 'giusta', altraEmail));
    server.guasto = Guasto.spento; // così si vede solo quello che è sul telefono
    async.subito();
    expect(chi(t)!.email, altraEmail);
    expect(t.inCoda, isEmpty);
    expect(t.c.read(ricordoProvider).mesi.values.expand((m) => m.spese).map((s) => s.id), isNot(contains('a')));
    expect(server.spese.keys, ['x'], reason: 'la spesa del primo non parte con l\'accesso del secondo');
  });

  prova('la risposta tardiva di un accesso finito non chiude quello nuovo', (async, server) {
    final t = Telefono(server);
    t.c.listen(sessioneProvider, (_, _) {});
    async.subito();
    aspetta(async, t.c.read(sessioneProvider.notifier).esci());
    aspetta(async, entra(t));
    aspetta(async, t.c.read(sessioneProvider.notifier).scaduta('chiave-1'));
    expect(chi(t), isNotNull);
    expect(t.deposito.voci.keys, contains(Chiavi.sessione));
  });

  prova('una voce rovinata sul telefono non impedisce di aprire l\'app', (async, server) {
    final deposito = DepositoCapriccioso()
      ..voci[Chiavi.sessione] = '{rovinata'
      ..voci[Chiavi(email).avvio] = '[]'
      ..voci[Chiavi(email).mese(gennaio)] = 'null'
      ..voci[Chiavi(email).inCoda('a')] = '{}';
    final t = Telefono(server, deposito: deposito, entrato: false)..guarda();
    async.subito();
    expect(chi(t), isNull);
    aspetta(async, entra(t));
    async.subito();
    expect(t.c.read(vistaMeseProvider(gennaio)).requireValue.totale, 0);
    expect(t.inCoda, isEmpty);
  });

  group('lo stato del server', () {
    prova('dice se la copia di sicurezza si fa', (async, server) {
      final t = Telefono(server);
      t.c.listen(statoServerProvider, (_, _) {});
      async.subito();
      final s = t.c.read(statoServerProvider).requireValue;
      expect((s.versione, s.copiaAttiva, s.dove, s.copie, s.errore), ('0.1.0', true, 'cloud', 9, null));
      expect(s.ultima, DateTime.fromMillisecondsSinceEpoch(1800000000 * 1000));
      expect(s.prova, DateTime.fromMillisecondsSinceEpoch(1799000000 * 1000));
    });

    prova('se non risponde lo dice subito, senza insistere', (async, server) {
      server.guasto = Guasto.spento;
      final t = Telefono(server);
      async.subito();
      t.c.listen(statoServerProvider, (_, _) {});
      async.subito();
      expect(t.c.read(statoServerProvider).error, isA<ErroreRete>());
      async.secondi(60);
      expect(server.richieste.where((r) => r == 'GET /stato').length, 1);
    });
  });
}
