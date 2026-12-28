import 'package:web/web.dart' as web;

/// Con un collegamento vero, e non cambiando l'indirizzo: la pagina di Carta resta dov'è, anche nell'app aggiunta alla
/// schermata Home. Chi si apre non sa da dove si arriva.
void apriFuori(Uri indirizzo) {
  final via = web.HTMLAnchorElement()
    ..href = '$indirizzo'
    ..rel = 'noopener noreferrer';
  if (indirizzo.isScheme('https') || indirizzo.isScheme('http')) via.target = '_blank';
  via.click();
}
