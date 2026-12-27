import 'package:flutter_test/flutter_test.dart';
import 'package:quaderno_app/progetti/progetto.dart';

import 'banco.dart';

final base = Avvio(
  categorie: [for (final c in categorie) Categoria.daJson(c)],
  progetti: [
    Progetto(id: 'p', nome: 'Bagno', budget: 450000, speso: 10000, spese: 2, ultima: DateTime(2027, 1, 13)),
    const Progetto(id: 'q', nome: 'Garage'),
  ],
  abitudini: const [
    Abitudine(descrizione: 'Conad', categoria: 'altro', ambito: Ambito.casa, pagamento: Pagamento.carta),
    Abitudine(descrizione: 'Bar', categoria: 'fuori', ambito: Ambito.personale, pagamento: Pagamento.contanti),
  ],
);

(int, int, DateTime?) conti(Avvio a, String progetto) {
  final p = a.progetto(progetto)!;
  return (p.speso, p.spese, p.ultima);
}

void main() {
  group('i conti dei progetti con quello che è in coda', () {
    final d13 = DateTime(2027, 1, 13), d16 = DateTime(2027, 1, 16), d2 = DateTime(2027, 1, 2);

    test('una spesa nuova', () {
      expect(conti(base.con(Operazione(n: 1, dopo: spesa('a', 500, progetto: 'p'))), 'p'), (10500, 3, d16));
      expect(
        conti(
          base.con(
            Operazione(
              n: 1,
              dopo: spesa('a', 500, progetto: 'p', data: d2),
            ),
          ),
          'p',
        ),
        (10500, 3, d13),
      );
      expect(conti(base.con(Operazione(n: 1, dopo: spesa('a', 500, progetto: 'q'))), 'q'), (500, 1, d16));
    });

    test('una corretta, spostata, tolta', () {
      final a = spesa('a', 500, progetto: 'p', data: d13);
      expect(conti(base.con(Operazione(n: 1, prima: a, dopo: a.con(importo: 700))), 'p'), (10200, 2, d13));
      final spostata = base.con(
        Operazione(
          n: 1,
          prima: a,
          dopo: a.con(progetto: () => 'q'),
        ),
      );
      expect((conti(spostata, 'p'), conti(spostata, 'q')), ((9500, 1, d13), (500, 1, d13)));
      expect(conti(base.con(Operazione(n: 1, prima: a)), 'p'), (9500, 1, d13));
      expect(conti(spostata.con(Operazione(n: 2, prima: a.con(progetto: () => 'q'))), 'q'), (0, 0, null));
    });

    test('togliere una spesa che il server non ha mai avuto non toglie niente dai conti', () {
      final o = Operazione(n: 1, dopo: spesa('a', 500, progetto: 'p')).tolta();
      expect((o.id, o.dopo, o.nuova), ('a', null, true));
      expect(conti(base.con(o), 'p'), (10000, 2, d13));
    });

    test('se il server non vuole toglierla conta ancora; se rifiuta una nuova conta lo stesso', () {
      final a = spesa('a', 500, progetto: 'p');
      expect(conti(base.con(Operazione(n: 1, prima: a, errore: 'No')), 'p'), (10000, 2, d13));
      expect(conti(base.con(Operazione(n: 1, dopo: a, errore: 'No')), 'p'), (10500, 3, d16));
    });

    test('di un progetto che non c\'è più non si accorge nessuno', () {
      expect(conti(base.con(Operazione(n: 1, dopo: spesa('a', 500, progetto: 'boh'))), 'p'), (10000, 2, d13));
    });
  });

  group('le abitudini', () {
    List<String> prime(Avvio a) => [for (final x in a.abitudini) '${x.descrizione} ${x.categoria}'];

    test('l\'ultima spesa insegna come segnare la prossima', () {
      final dopo = base.con(Operazione(n: 1, dopo: spesa('a', 500, descrizione: 'CONAD')));
      expect(prime(dopo), ['CONAD alimentari', 'Bar fuori']);
    });

    test('anche correggere la categoria, ma non la nota di una spesa vecchia', () {
      final vecchia = spesa('a', 500, descrizione: 'Conad', categoria: 'casa');
      final nota = base.con(
        Operazione(
          n: 1,
          prima: vecchia,
          dopo: vecchia.con(nota: 'due buste'),
        ),
      );
      expect(prime(nota).first, 'Conad altro');
      final categoria = base.con(
        Operazione(
          n: 1,
          prima: vecchia,
          dopo: vecchia.con(categoria: 'alimentari'),
        ),
      );
      expect(prime(categoria).first, 'Conad alimentari');
    });

    test('un rimborso e una spesa tolta non insegnano niente', () {
      expect(prime(base.con(Operazione(n: 1, dopo: spesa('r', -5, rimborsoDi: 'a')))), prime(base));
      expect(prime(base.con(Operazione(n: 1, prima: spesa('a', 500)))), prime(base));
    });
  });

  test('un\'operazione scritta sul telefono torna uguale', () {
    final a = spesa('a', 500, progetto: 'p', nota: 'è');
    for (final o in [
      Operazione(n: 1, dopo: a),
      Operazione(n: 2, prima: a, dopo: a.con(importo: 7), errore: 'No'),
      Operazione(n: 3, prima: a),
      Operazione(n: 4, dopo: a).tolta(),
    ]) {
      final riletta = Operazione.daJson(jsonGiro(o));
      expect(jsonGiro(riletta), jsonGiro(o));
      expect((riletta.nuova, riletta.vale, riletta.id), (o.nuova, o.vale, 'a'));
    }
  });

  prova('l\'avvio ricordato vale anche senza rete, con le spese e le abitudini appena scritte', (async, server) {
    server.mettiProgetto('p', 'Bagno', budget: 1000);
    final t = Telefono(server)..guarda();
    expect(t.c.read(avvioProvider), isA<AsyncLoading<Avvio>>());
    async.subito();
    expect(t.avvio!.progetti.single.nome, 'Bagno');
    t.chiudi();

    server.guasto = Guasto.spento;
    final dopo = Telefono(server, deposito: t.deposito)..guarda();
    async.subito();
    aspetta(async, dopo.coda.salva(spesa('a', 300, progetto: 'p', descrizione: 'Colla', categoria: 'casa')));
    expect((dopo.avvio!.progetti.single.speso, dopo.avvio!.progetti.single.resta), (300, 700));
    expect(dopo.avvio!.abitudini.first.descrizione, 'Colla');
  });

  prova('mai letto e senza rete è un errore', (async, server) {
    server.guasto = Guasto.spento;
    final t = Telefono(server)..guarda();
    async.subito();
    expect(t.c.read(avvioProvider).error, isA<ErroreRete>());
  });

  prova('una correzione fatta altrove non resta nei conti: dopo aver mandato la mia si richiedono', (async, server) {
    server.mettiProgetto('p', 'Bagno');
    server.mettiSpesa(spesa('a', 100, progetto: 'p', modificata: 5));
    final t = Telefono(server)..guarda();
    async.subito();
    server.mettiSpesa(spesa('a', 150, progetto: 'p', modificata: 50)); // dal PC
    server.mettiSpesa(spesa('b', 1000, progetto: 'p', modificata: 60));
    aspetta(
      async,
      t.coda.salva(
        spesa('a', 120, progetto: 'p'),
        prima: spesa('a', 100, progetto: 'p', modificata: 5),
      ),
    );
    async.subito();
    expect(t.speso('p'), 1120);
  });
}
