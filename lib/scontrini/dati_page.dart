import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/euro.dart';
import '../comune/icone.dart';
import '../comune/oggi.dart';
import '../comune/parole.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import '../spese/cornice.dart';
import '../spese/fogli.dart';
import '../spese/spesa.dart';
import 'bozza_scontrino.dart';
import 'parti_scontrino.dart';
import 'scontrino.dart';
import 'scontrino_aperto.dart';

/// Tutti i dati fiscali di uno scontrino, da correggere uno per uno. Sono gli stessi di «Controlla»: quello che si cambia
/// qui vale lì, e parte quando si conferma.
class DatiPage extends ConsumerWidget {
  const DatiPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final letto = ref.watch(scontrinoProvider(id)), b = ref.watch(daControllareProvider(id));
    if (b == null) {
      return Pagina(
        titolo: 'Dati fiscali',
        corpo: letto.hasError
            ? Messaggio(
                titolo: 'Lo scontrino non arriva',
                testo: fraseErrore(letto.error),
                azione: 'Riprova',
                onAzione: () => ref.invalidate(scontrinoProvider(id)),
              )
            : Text('Prendo lo scontrino…', style: Stile.testo(14, colore: Sistem.tenue)),
      );
    }
    final s = b.adesso, oggi = ref.watch(oggiProvider), data = b.data;
    void correggi(Scontrino Function(Scontrino s) come) =>
        ref.read(bozzaScontrinoProvider(id).notifier).scrivi(ref.read(daControllareProvider(id))!.correggi(come));

    return Pagina(
      titolo: 'Dati fiscali',
      piede: Pulsante('Fatto', alto: 56, onTap: () => esci(context)),
      corpo: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Scheda(
            righe: [
              CampoRiga(
                'Negozio',
                valore: s.nome ?? '',
                stile: Stile.nome(14),
                maiuscole: TextCapitalization.words,
                righe: 2,
                onCambiato: (t) => correggi((s) => s.con(nome: () => _testo(t))),
              ),
              CampoRiga(
                'Indirizzo',
                valore: s.indirizzo ?? '',
                maiuscole: TextCapitalization.words,
                righe: 3,
                lunghezza: 200,
                onCambiato: (t) => correggi((s) => s.con(indirizzo: () => _testo(t))),
              ),
              CampoRiga(
                'Partita IVA',
                valore: s.partitaIva ?? '',
                stile: Stile.numeri(14),
                tastiera: TextInputType.number,
                lunghezza: 16,
                ultimo: true,
                onCambiato: (t) => correggi((s) => s.con(partitaIva: () => _testo(t))),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Scheda(
            righe: [
              CampoRiga(
                'Documento n.',
                valore: s.numero ?? '',
                vuoto: '0000-0000',
                stile: Stile.numeri(14),
                lunghezza: 40,
                onCambiato: (t) => correggi((s) => s.con(numero: () => _testo(t))),
              ),
              CampoRiga(
                'Matricola',
                valore: s.matricola ?? '',
                stile: Stile.numeri(14),
                maiuscole: TextCapitalization.characters,
                lunghezza: 40,
                ultimo: true,
                onCambiato: (t) => correggi((s) => s.con(matricola: () => _testo(t)?.toUpperCase())),
              ),
              RigaValore(
                'Quando',
                data == null ? 'Da scegliere' : giornoIntero(data, oggi),
                icona: Icone.calendario,
                onTap: () async {
                  final giorno = await chiediGiorno(context, data ?? oggi, oggi);
                  if (giorno != null) correggi((s) => s.con(data: () => giorno));
                },
              ),
              CampoRiga(
                'Ora',
                valore: s.ora ?? '',
                vuoto: '00:00',
                stile: Stile.numeri(14),
                tastiera: TextInputType.datetime,
                lunghezza: 5,
                ultimo: true,
                onCambiato: (t) => correggi((s) => s.con(ora: () => ora(t))),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Scheda(
            righe: [
              CampoRiga(
                'Totale',
                valore: s.totale == null ? '' : euro(s.totale!),
                vuoto: '0,00',
                stile: Stile.numeri(22, alto: 1.2),
                tastiera: const TextInputType.numberWithOptions(decimal: true),
                lunghezza: 12,
                ultimo: true,
                onCambiato: (t) => correggi((s) => s.con(totale: () => _importo(t))),
              ),
              RigaValore(
                'Pagato con',
                (s.pagamento ?? Pagamento.carta).nome,
                onTap: () async {
                  final scelto = await scegli<Pagamento>(
                    context,
                    titolo: 'Pagato con',
                    attuale: s.pagamento ?? Pagamento.carta,
                    voci: [for (final p in Pagamento.values) (valore: p, nome: p.nome, nota: null, segno: null)],
                  );
                  if (scelto != null) correggi((s) => s.con(pagamento: () => scelto.$1));
                },
              ),
              // In contanti non ce n'è uno; ma se è già scritto si deve poter togliere
              if (s.transazione != null || s.pagamento != Pagamento.contanti)
                CampoRiga(
                  'Codice transazione',
                  valore: s.transazione ?? '',
                  vuoto: 'AUT 000000',
                  stile: Stile.numeri(14),
                  maiuscole: TextCapitalization.characters,
                  righe: 3,
                  lunghezza: 200,
                  ultimo: true,
                  onCambiato: (t) => correggi((s) => s.con(transazione: () => _testo(t))),
                ),
            ],
          ),
          Titoletto(
            'IVA',
            sopra: 14,
            azione: 'Aggiungi',
            onAzione: () => correggi(
              (s) => s.con(
                iva: [
                  ...s.iva,
                  const VoceIva(aliquota: '22'),
                ],
              ),
            ),
          ),
          Scheda(
            righe: [
              if (s.iva.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  child: Text('Nessuna aliquota', style: Stile.testo(14, colore: Sistem.tenue)),
                ),
              for (final (i, v) in s.iva.indexed)
                _Iva(
                  v,
                  key: ValueKey((s.iva.length, i)),
                  onCambiata: (nuova) =>
                      correggi((s) => s.con(iva: [for (final (j, x) in s.iva.indexed) j == i ? nuova : x])),
                  onTolta: () => correggi(
                    (s) => s.con(
                      iva: [
                        for (final (j, x) in s.iva.indexed)
                          if (j != i) x,
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Scheda(
            righe: [
              CampoRiga(
                'Codice fiscale',
                valore: s.codiceFiscale ?? '',
                stile: Stile.numeri(14),
                maiuscole: TextCapitalization.characters,
                lunghezza: 16,
                onCambiato: (t) => correggi((s) => s.con(codiceFiscale: () => _testo(t)?.toUpperCase())),
              ),
              CampoRiga(
                'Codice lotteria',
                valore: s.codiceLotteria ?? '',
                stile: Stile.numeri(14),
                maiuscole: TextCapitalization.characters,
                lunghezza: 16,
                onCambiato: (t) => correggi((s) => s.con(codiceLotteria: () => _testo(t)?.toUpperCase())),
              ),
              CampoRiga(
                'Nota',
                valore: s.nota,
                maiuscole: TextCapitalization.sentences,
                righe: 4,
                lunghezza: 2000,
                ultimo: true,
                onCambiato: (t) => correggi((s) => s.con(nota: t.trim())),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String? _testo(String t) => t.trim().isEmpty ? null : t.trim();

int? _importo(String t) => switch (centesimi(t)) {
  null || 0 => null,
  final c => c,
};

/// «11.42» → «11:42», «9:05» → «09:05». Null se non è un'ora.
String? ora(String testo) {
  final m = RegExp(r'^([01]?\d|2[0-3])[:.,]?([0-5]\d)$').firstMatch(testo.trim());
  return m == null ? null : '${m[1]!.padLeft(2, '0')}:${m[2]}';
}

/// Una riga del riepilogo IVA: l'aliquota, su quanto e quanta.
class _Iva extends StatelessWidget {
  const _Iva(this.voce, {super.key, required this.onCambiata, required this.onTolta});

  final VoceIva voce;
  final ValueChanged<VoceIva> onCambiata;
  final VoidCallback onTolta;

  @override
  Widget build(BuildContext context) {
    VoceIva con({String? aliquota, (int?,)? imponibile, (int?,)? imposta}) => VoceIva(
      aliquota: aliquota ?? voce.aliquota,
      imponibile: imponibile == null ? voce.imponibile : imponibile.$1,
      imposta: imposta == null ? voce.imposta : imposta.$1,
    );
    const soldi = TextInputType.numberWithOptions(decimal: true);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CampoRiga(
                'Aliquota',
                valore: voce.aliquota,
                stile: Stile.numeri(14),
                lunghezza: 5,
                onCambiato: (t) => onCambiata(con(aliquota: t.replaceAll('%', '').trim().toUpperCase())),
              ),
              CampoRiga(
                'Imponibile',
                valore: voce.imponibile == null ? '' : euro(voce.imponibile!),
                stile: Stile.numeri(14),
                tastiera: soldi,
                lunghezza: 12,
                onCambiato: (t) => onCambiata(con(imponibile: (centesimi(t),))),
              ),
              CampoRiga(
                'Imposta',
                valore: voce.imposta == null ? '' : euro(voce.imposta!),
                stile: Stile.numeri(14),
                tastiera: soldi,
                lunghezza: 12,
                ultimo: true,
                onCambiato: (t) => onCambiata(con(imposta: (centesimi(t),))),
              ),
            ],
          ),
        ),
        PulsanteIcona(Icone.cestino, etichetta: "Togli l'aliquota ${voce.detta}", lato: 18, onTap: onTolta),
      ],
    );
  }
}
