import 'package:flutter_test/flutter_test.dart';
import 'package:quaderno_app/progetti/progetto.dart';

import '../stato/banco.dart';

import 'package:quaderno_app/spese/frase.dart';

/// Sabato 16 gennaio 2027, come nei disegni.
final oggi = DateTime(2027, 1, 16);
DateTime g(int giorno, [int mese = 1, int anno = 2027]) => DateTime(anno, mese, giorno);

const casa = Ambito.casa, personale = Ambito.personale;
const contanti = Pagamento.contanti, bonifico = Pagamento.bonifico, addebito = Pagamento.addebito;

final avvio = Avvio(
  categorie: [for (final c in categorie) Categoria.daJson(c)],
  progetti: const [
    Progetto(id: 'bagno', nome: 'Bagno'),
    Progetto(id: 'garage', nome: 'Garage'),
    Progetto(id: 'terrazzo', nome: 'Terrazzo', stato: StatoProgetto.daFare),
    Progetto(id: 'cucina', nome: 'Cucina', stato: StatoProgetto.finito),
    Progetto(id: 'piccolo', nome: 'Bagno piccolo'),
    Progetto(id: 'elettrico', nome: 'Impianto elettrico'),
    Progetto(id: 'citta', nome: 'Casa in città'),
    Progetto(id: 'due', nome: 'Giardino 2'),
  ],
  abitudini: const [
    Abitudine(descrizione: 'Conad', categoria: 'alimentari', ambito: casa, pagamento: Pagamento.carta),
    Abitudine(descrizione: 'Palestra', categoria: 'abbonamenti', ambito: personale, pagamento: addebito),
    Abitudine(descrizione: 'Caffè al distributore', categoria: 'fuori', ambito: personale, pagamento: contanti),
  ],
);

FraseLetta leggi(String testo) => leggiFrase(testo, oggi: oggi, avvio: avvio);

/// Che cosa deve capire: tutto quello che non è scritto qui deve restare com'è quando nessuno dice niente.
void capisce(
  String testo, {
  int? importo,
  String descrizione = '',
  DateTime? data,
  String? categoria,
  Ambito ambito = personale,
  Pagamento pagamento = Pagamento.carta,
  String? progetto,
}) => test('«$testo»', () {
  final f = leggi(testo);
  expect(
    (f.importo, f.descrizione, iso(f.data), f.categoria, f.ambito.nome, f.pagamento.nome, f.progetto),
    (importo, descrizione, iso(data ?? oggi), categoria, ambito.nome, pagamento.nome, progetto),
  );
});

void main() {
  group('gli importi', () {
    capisce('bar 3,20', importo: 320, descrizione: 'Bar', categoria: 'fuori');
    capisce('42.50 conad', importo: 4250, descrizione: 'Conad', categoria: 'alimentari', ambito: casa);
    capisce('caffè 1.20', importo: 120, descrizione: 'Caffè', categoria: 'fuori');
    capisce('caffè 1,2', importo: 120, descrizione: 'Caffè', categoria: 'fuori');
    capisce('divano 1.234,56', importo: 123456, descrizione: 'Divano', categoria: 'casa', ambito: casa);
    capisce('divano 1234,5', importo: 123450, descrizione: 'Divano', categoria: 'casa', ambito: casa);
    capisce('divano 1234', importo: 123400, descrizione: 'Divano', categoria: 'casa', ambito: casa);
    capisce('divano 1.234', importo: 123400, descrizione: 'Divano', categoria: 'casa', ambito: casa);
    for (final scritto in ['€38', '€ 38', '38€', '38 €', '38 euro', '38euro', '38,00', '38,00€', 'euro 38', '-38']) {
      capisce('pizza $scritto', importo: 3800, descrizione: 'Pizza', categoria: 'fuori');
    }
    capisce('caffè 3 euro e 20', importo: 320, descrizione: 'Caffè', categoria: 'fuori');
    capisce('caffè 3 euro e 20 centesimi', importo: 320, descrizione: 'Caffè', categoria: 'fuori');
    capisce('caffè 3€ e 5', importo: 305, descrizione: 'Caffè', categoria: 'fuori');
    capisce('caffè 3 euro 20', importo: 320, descrizione: 'Caffè', categoria: 'fuori');
    capisce('pranzo 12 e 50', importo: 1250, descrizione: 'Pranzo', categoria: 'fuori');
    capisce('12 e 50 bar', importo: 1250, descrizione: 'Bar', categoria: 'fuori');
    capisce('gelato 3 euro e mezzo', importo: 350, descrizione: 'Gelato', categoria: 'fuori');
    capisce('caffè 90 centesimi', importo: 90, descrizione: 'Caffè', categoria: 'fuori');
    capisce('caparra 3mila euro', importo: 300000, descrizione: 'Caparra');
    capisce('pane a 3 euro', importo: 300, descrizione: 'Pane', categoria: 'alimentari', ambito: casa);
    capisce('pizza circa 15', importo: 1500, descrizione: 'Pizza', categoria: 'fuori');
  });

  group('i giorni', () {
    void conad(String quando, DateTime data) => capisce(
      'Conad 42,50 $quando',
      importo: 4250,
      descrizione: 'Conad',
      data: data,
      categoria: 'alimentari',
      ambito: casa,
    );

    conad('oggi', g(16));
    conad('ieri', g(15));
    conad('di ieri', g(15));
    conad('stamattina', g(16));
    for (final altroIeri in ["l'altro ieri", 'l’altro ieri', 'altro ieri', 'altroieri', "l'altroieri", 'avantieri']) {
      conad(altroIeri, g(14));
    }
    conad('lunedì', g(11));
    conad('lunedi', g(11));
    conad("lunedi'", g(11));
    conad('Lunedì', g(11));
    conad('lunedì scorso', g(11));
    conad('domenica scorsa', g(10));
    conad('sabato', g(16));
    conad('sabato scorso', g(9));
    conad('venerdì sera', g(15));
    conad('il 7', g(7));
    conad("l'8", g(8));
    conad("l'11", g(11));
    conad('il 20', g(20, 12, 2026));
    conad('il 31', g(31, 12, 2026));
    conad('7 gennaio', g(7));
    conad('il 7 gennaio', g(7));
    conad('del 7 gen', g(7));
    conad('20 gennaio', g(20, 1, 2026));
    conad('3 dicembre', g(3, 12, 2026));
    conad('7 gennaio 2026', g(7, 1, 2026));
    conad('il primo gennaio', g(1));
    conad('1° gennaio', g(1));
    conad('il primo', g(1));
    conad('il 7/1', g(7));
    conad('7/1', g(7));
    conad('7/1/2027', g(7));
    conad('07/01/27', g(7));
    conad('7-1-2027', g(7));
    conad('31/12', g(31, 12, 2026));
    conad('venerdì 15', g(15));
    conad('venerdì 15 gennaio', g(15));
    conad('3 giorni fa', g(13));
    conad('due giorni fa', g(14));
    conad('una settimana fa', g(9));
    conad('un mese fa', g(16, 12, 2026));

    capisce('cena ieri sera 45', importo: 4500, descrizione: 'Cena', data: g(15), categoria: 'fuori');
    capisce('cena 40 del 9', importo: 4000, descrizione: 'Cena', data: g(9), categoria: 'fuori');
    capisce('7 gennaio 45 cena', importo: 4500, descrizione: 'Cena', data: g(7), categoria: 'fuori');
    capisce('caparra 7 gennaio 1500', importo: 150000, descrizione: 'Caparra', data: g(7));
    capisce(
      'affitto 700 il primo',
      importo: 70000,
      descrizione: 'Affitto',
      data: g(1),
      categoria: 'casa',
      ambito: casa,
    );
    // un numero solo: sono i soldi, anche se ieri era proprio venerdì 15
    capisce('pizza venerdì 15', importo: 1500, descrizione: 'Pizza', data: g(15), categoria: 'fuori');
    capisce('pizza venerdì 14', importo: 1400, descrizione: 'Pizza', data: g(15), categoria: 'fuori');
    // non è una data: resta scritto com'è
    capisce('caparra 12 30 febbraio', importo: 1200, descrizione: 'Caparra 30 febbraio');
    capisce(
      'bolletta gas gennaio 85,20',
      importo: 8520,
      descrizione: 'Bolletta gas gennaio',
      categoria: 'bollette',
      ambito: casa,
    );

    test('il 29 febbraio è quello dell\'ultimo anno bisestile, il 31 quello dell\'ultimo mese che ce l\'ha', () {
      expect(iso(leggi('bar 2 29 febbraio').data), '2024-02-29');
      final marzo = leggiFrase('bar 2 il 31', oggi: DateTime(2027, 3, 16), avvio: avvio);
      expect(iso(marzo.data), '2027-01-31');
      final fineMarzo = leggiFrase('bar 2 un mese fa', oggi: DateTime(2027, 3, 31), avvio: avvio);
      expect(iso(fineMarzo.data), '2027-02-28');
    });
  });

  group('come si è pagato', () {
    void conad(String come, Pagamento pagamento) => capisce(
      'Conad 42,50 $come',
      importo: 4250,
      descrizione: 'Conad',
      categoria: 'alimentari',
      ambito: casa,
      pagamento: pagamento,
    );

    conad('carta', Pagamento.carta);
    conad('con la carta', Pagamento.carta);
    conad('con carta di credito', Pagamento.carta);
    conad('col bancomat', Pagamento.carta);
    conad('contanti', contanti);
    conad('in contanti', contanti);
    conad('a contanti', contanti);
    conad('con bonifico', bonifico);
    conad('pagato in contanti', contanti);

    capisce(
      'idraulico 480 bonifico il 7',
      importo: 48000,
      descrizione: 'Idraulico',
      data: g(7),
      categoria: 'casa',
      ambito: casa,
      pagamento: bonifico,
    );
    capisce(
      'luce 67,30 addebito',
      importo: 6730,
      descrizione: 'Luce',
      categoria: 'bollette',
      ambito: casa,
      pagamento: addebito,
    );
    capisce(
      'addebito tim 12,99',
      importo: 1299,
      descrizione: 'TIM',
      categoria: 'bollette',
      ambito: casa,
      pagamento: addebito,
    );
    capisce('carta igienica 3,50', importo: 350, descrizione: 'Carta igienica');
    capisce(
      'carta da parati 45 in contanti',
      importo: 4500,
      descrizione: 'Carta da parati',
      categoria: 'casa',
      ambito: casa,
      pagamento: contanti,
    );
  });

  group('i progetti', () {
    void piastrelle(String come, String? progetto, {String descrizione = 'Piastrelle'}) =>
        capisce(come, importo: 32000, descrizione: descrizione, categoria: 'casa', ambito: casa, progetto: progetto);

    capisce(
      'vernice 38 euro progetto bagno',
      importo: 3800,
      descrizione: 'Vernice',
      categoria: 'casa',
      ambito: casa,
      progetto: 'bagno',
    );
    piastrelle('piastrelle 320 per il bagno', 'bagno');
    piastrelle('piastrelle 320 per bagno', 'bagno');
    piastrelle('piastrelle per il progetto bagno 320', 'bagno');
    piastrelle('Piastrelle BAGNO 320', 'bagno');
    piastrelle('piastrelle del bagno 320', 'bagno');
    piastrelle('piastrelle in garage 320', 'garage');
    piastrelle('piastrelle 320 terrazzo', 'terrazzo');
    piastrelle('bagno piccolo piastrelle 320', 'piccolo');
    piastrelle('piastrelle 320 per la casa in citta', 'citta');
    piastrelle('piastrelle 320 progetto giardino 2', 'due');
    piastrelle('piastrelle giardino 2 320', 'due');
    piastrelle('piastrelle 320 progetto elettrico', 'elettrico');
    // finito: si può nominare, ma solo apposta
    piastrelle('piastrelle 320 progetto cucina', 'cucina');
    piastrelle('piastrelle 320 per la cucina', null, descrizione: 'Piastrelle per la cucina');
    piastrelle('piastrelle 320 progetto soggiorno', null, descrizione: 'Piastrelle progetto soggiorno');
    piastrelle('bagno 320', 'bagno', descrizione: 'Bagno');
    piastrelle('320 progetto bagno', 'bagno', descrizione: '');
    capisce('mobile da bagno 250', importo: 25000, descrizione: 'Mobile da bagno', categoria: 'casa', ambito: casa);
    capisce('bagno schiuma 3,50', importo: 350, descrizione: 'Bagno schiuma');
    capisce('regalo per Marco 30', importo: 3000, descrizione: 'Regalo per Marco');
  });

  group('per chi', () {
    capisce('Conad 42,50 personale', importo: 4250, descrizione: 'Conad', categoria: 'alimentari');
    capisce('sedia 45 di casa', importo: 4500, descrizione: 'Sedia', ambito: casa);
    capisce('spesa di casa 80', importo: 8000, descrizione: 'Spesa', categoria: 'alimentari', ambito: casa);
    capisce('detersivo per la casa 5', importo: 500, descrizione: 'Detersivo', ambito: casa);
    capisce('cura personale 12', importo: 1200, descrizione: 'Cura personale', categoria: 'persona');
    capisce('vernice 38 bagno personale', importo: 3800, descrizione: 'Vernice', categoria: 'casa', progetto: 'bagno');
  });

  group('i numeri che sono della cosa', () {
    void nellaCosa(String testo, int importo, String descrizione, String? categoria) => capisce(
      testo,
      importo: importo,
      descrizione: descrizione,
      categoria: categoria,
      ambito: categoria == 'casa' ? casa : personale,
    );

    nellaCosa('piastrelle 60x60 612,40', 61240, 'Piastrelle 60x60', 'casa');
    nellaCosa('piastrelle 60 x 60 612', 61200, 'Piastrelle 60 x 60', 'casa');
    nellaCosa('Q8 50 euro', 5000, 'Q8', 'trasporti');
    nellaCosa('q8 50', 5000, 'Q8', 'trasporti');
    nellaCosa('lampadine led 10w 12,90', 1290, 'Lampadine led 10w', 'casa');
    nellaCosa('lampadine 10 watt 12', 1200, 'Lampadine 10 watt', 'casa');
    nellaCosa('2 caffè 2,40', 240, '2 caffè', 'fuori');
    nellaCosa('2 caffè 2', 200, '2 caffè', 'fuori');
    nellaCosa('3 birre 15', 1500, '3 birre', 'fuori');
    nellaCosa('15 3 birre', 1500, '3 birre', 'fuori');
    nellaCosa('raccordo 1/2 4,50', 450, 'Raccordo 1/2', 'casa');
    nellaCosa('tubo da 3/4 12,50', 1250, 'Tubo da 3/4', 'casa');
    nellaCosa('trapano 18 V 89', 8900, 'Trapano 18 V', 'casa');
    nellaCosa('cavo 2,5 35', 3500, 'Cavo 2,5', 'casa');
    nellaCosa('iPhone 15 899', 89900, 'iPhone 15', null);
    nellaCosa('assicurazione auto 2027 450', 45000, 'Assicurazione auto 2027', 'trasporti');
    nellaCosa('fattura n. 12 480', 48000, 'Fattura n. 12', null);
    nellaCosa('parcheggio 2 ore 3 euro', 300, 'Parcheggio 2 ore', 'trasporti');
    nellaCosa('scarpe taglia 42 89', 8900, 'Scarpe taglia 42', 'persona');
    nellaCosa('cinema 18 2 biglietti', 1800, 'Cinema 2 biglietti', null);
    nellaCosa('ordine 4058271 23,90', 2390, 'Ordine 4058271', null);
    nellaCosa('vernice 2 latte da 19 euro 38 euro', 3800, 'Vernice 2 latte da 19 euro', 'casa');
    nellaCosa('sconto 20% scarpe 45', 4500, 'Sconto 20% scarpe', 'persona');
    nellaCosa('maglietta 15 h&m', 1500, 'Maglietta h&m', 'persona');
    nellaCosa('biglietti concerto 2 x 45 euro', 9000, 'Biglietti concerto', null);
    nellaCosa('caffè 2x1,20', 240, 'Caffè', 'fuori');
    nellaCosa('2x45 euro biglietti', 9000, 'Biglietti', null);
    nellaCosa('chiave del 13 5 euro', 500, 'Chiave del 13', null);
    nellaCosa('box12 34', 3400, 'Box12', null);
    nellaCosa('tappeto 2 x 1,50 89', 8900, 'Tappeto 2 x 1,50', 'casa');
    nellaCosa('aperitivo 8 euro a testa 16', 1600, 'Aperitivo 8 euro a testa', 'fuori');
    nellaCosa('presa schuko 3,20', 320, 'Presa schuko', 'casa');
    capisce('latte 2 litri', descrizione: 'Latte 2 litri', categoria: 'alimentari', ambito: casa);
    capisce('bollo auto 2027', descrizione: 'Bollo auto 2027', categoria: 'trasporti');
  });

  group('come si detta', () {
    capisce(
      'Ho speso 42 euro e 50 al Conad ieri',
      importo: 4250,
      descrizione: 'Conad',
      data: g(15),
      categoria: 'alimentari',
      ambito: casa,
    );
    capisce(
      "Ieri ho pagato l'idraulico 480 euro con un bonifico",
      importo: 48000,
      descrizione: 'Idraulico',
      data: g(15),
      categoria: 'casa',
      ambito: casa,
      pagamento: bonifico,
    );
    capisce(
      'ho comprato la vernice per il bagno a 38 euro',
      importo: 3800,
      descrizione: 'Vernice',
      categoria: 'casa',
      ambito: casa,
      progetto: 'bagno',
    );
    capisce('20 euro di benzina', importo: 2000, descrizione: 'Benzina', categoria: 'trasporti');
    capisce('al bar 3,20', importo: 320, descrizione: 'Bar', categoria: 'fuori');
    capisce(
      'ho fatto la spesa da Lidl 80 euro',
      importo: 8000,
      descrizione: 'Spesa da Lidl',
      categoria: 'alimentari',
      ambito: casa,
    );
    capisce('Cena da Mario 35', importo: 3500, descrizione: 'Cena da Mario', categoria: 'fuori');
    capisce('la spesa 45', importo: 4500, descrizione: 'Spesa', categoria: 'alimentari', ambito: casa);
    capisce('La Feltrinelli 23,90', importo: 2390, descrizione: 'La Feltrinelli');
    capisce(
      'pagato 120 euro il meccanico con il bancomat mercoledì',
      importo: 12000,
      descrizione: 'Meccanico',
      data: g(13),
      categoria: 'trasporti',
    );
    capisce(
      'Tecnomat, 84,30 €, per il bagno.',
      importo: 8430,
      descrizione: 'Tecnomat',
      categoria: 'casa',
      ambito: casa,
      progetto: 'bagno',
    );
    capisce('leroy merlin 56', importo: 5600, descrizione: 'Leroy Merlin', categoria: 'casa', ambito: casa);
  });

  group('le abitudini vengono prima del dizionario', () {
    capisce('palestra 45', importo: 4500, descrizione: 'Palestra', categoria: 'abbonamenti', pagamento: addebito);
    capisce(
      'PALESTRA 45 contanti',
      importo: 4500,
      descrizione: 'Palestra',
      categoria: 'abbonamenti',
      pagamento: contanti,
    );
    capisce(
      'caffe al distributore 0,60',
      importo: 60,
      descrizione: 'Caffè al distributore',
      categoria: 'fuori',
      pagamento: contanti,
    );
    capisce(
      'palestra 45 bagno',
      importo: 4500,
      descrizione: 'Palestra',
      categoria: 'abbonamenti',
      ambito: casa,
      pagamento: addebito,
      progetto: 'bagno',
    );
  });

  group('vuote e senza senso', () {
    for (final niente in ['', '   ', '!!!', ',,,', '€', 'euro', 'il', 'per', '0', '0,00', '- -', '\n\t', '()']) {
      test('«$niente» non dice niente, e non si rompe', () {
        final f = leggi(niente);
        expect((f.importo, iso(f.data), f.categoria, f.progetto), (null, iso(oggi), null, null));
        expect(f.completa, isFalse);
      });
    }
    capisce('ciao', descrizione: 'Ciao');
    capisce('42', importo: 4200);
    capisce('ieri', data: g(15));
    capisce('regalo 0', descrizione: 'Regalo 0');
    capisce('🍕 12', importo: 1200, descrizione: '🍕');
    capisce('99999999', descrizione: '99999999');
    capisce('caffè caffè caffè', descrizione: 'Caffè caffè caffè', categoria: 'fuori');

    test('una frase lunghissima si accorcia a quello che il server accetta', () {
      final f = leggi('${'parola ' * 100} 12,50');
      expect(f.importo, 1250);
      expect(f.descrizione.length, lessThanOrEqualTo(120));
      expect(f.descrizione, isNot(endsWith(' ')));
    });

    test('mentre si scrive non si rompe mai', () {
      const lunga =
          "Ho pagato l'idraulico 1.480 euro e 50 per il bagno piccolo venerdì 15 gennaio 2027 con un bonifico!";
      for (var i = 0; i <= lunga.length; i++) {
        leggi(lunga.substring(0, i));
        leggi(lunga.substring(i));
      }
    });
  });

  test('senza le categorie del profilo propone lo stesso, ma non una che non c\'è', () {
    final senza = leggiFrase('vernice 38', oggi: oggi, avvio: const Avvio());
    expect(senza.categoria, 'casa');
    const poche = Avvio(
      categorie: [Categoria(id: 'alimentari', nome: 'Alimentari')],
    );
    expect(leggiFrase('vernice 38', oggi: oggi, avvio: poche).categoria, isNull);
  });
}
