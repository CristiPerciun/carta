// Le proposte per la prima volta: dalla seconda in poi contano le abitudini, cioè come l'ha segnata chi scrive. Per
// questo basta poco, e quello che può voler dire due cose diverse non c'è.

/// In minuscolo e senza accenti. Una lettera resta una lettera, così le posizioni sono quelle del testo vero.
String liscia(String testo) => String.fromCharCodes(testo.codeUnits.map(_liscia));

const _conSegno = 'àáâäãèéêëìíîïòóôöõùúûüçñ’‘`´×–—−';
const _senza = "aaaaaeeeeiiiiooooouuuucn''''x---";
final _uguali = {for (var i = 0; i < _senza.length; i++) _conSegno.codeUnitAt(i): _senza.codeUnitAt(i)};

int _liscia(int lettera) {
  final minuscola = String.fromCharCode(lettera).toLowerCase();
  final c = minuscola.length == 1 ? minuscola.codeUnitAt(0) : lettera;
  return _uguali[c] ?? c;
}

/// L'id della categoria che si propone per una descrizione già [liscia], o null.
String? categoriaDi(String descrizione) {
  // Un negozio dice più di una cosa: il caffè dell'Esselunga è spesa, non bar
  for (final MapEntry(key: categoria, value: cerca) in _negoziDi.entries) {
    if (cerca.hasMatch(descrizione)) return categoria;
  }
  String? trovata;
  var dove = descrizione.length;
  for (final MapEntry(key: categoria, value: cerca) in _coseDi.entries) {
    // vale la prima parola che si riconosce: «lampadina luce calda» è una lampadina
    final m = cerca.firstMatch(descrizione);
    if (m != null && m.start < dove) (trovata, dove) = (categoria, m.start);
  }
  return trovata;
}

/// Come si scrive il nome di un negozio conosciuto, se la descrizione è solo quello: «leroy merlin» → «Leroy Merlin».
String? nomeDi(String descrizione) => _nomi[descrizione];

const _negozi = {
  'alimentari': [
    'Conad', 'Esselunga', 'Coop', 'Ipercoop', 'Lidl', 'Eurospin', 'Aldi', 'Penny', 'Penny Market', 'MD', 'Carrefour', //
    'Pam', 'Despar', 'Eurospar', 'Interspar', 'Famila', 'Bennet', 'Iper', 'Sigma', 'Crai', 'Dpiù', "IN's", 'Tigros',
    'Unes', 'NaturaSì', 'Todis', 'Sisa', 'A&O', 'Il Gigante', 'Iperal',
  ],
  'casa': [
    'Tecnomat', 'Bricoman', 'Leroy Merlin', 'OBI', 'Brico', 'Bricocenter', 'Brico Io', 'Bricofer', 'IKEA', //
    'Mondo Convenienza', 'Kasanova', "Maury's", 'JYSK', 'Maisons du Monde', 'Poltronesofà',
  ],
  'bollette': [
    'Enel', 'Plenitude', 'Iren', 'Hera', 'A2A', 'Edison', 'Sorgenia', 'NeN', 'Pulsee', 'Acea', 'Fastweb', 'TIM', //
    'Vodafone', 'WindTre', 'Iliad', 'Ho Mobile',
  ],
  'abbonamenti': [
    'Netflix', 'Spotify', 'Disney+', 'Amazon Prime', 'Prime Video', 'DAZN', 'Sky', 'Now TV', 'YouTube Premium', //
    'Apple Music', 'iCloud', 'Google One', 'ChatGPT', 'Audible', 'PlayStation Plus',
  ],
  'trasporti': [
    'Q8', 'Eni', 'Agip', 'IP', 'Esso', 'Tamoil', 'Shell', 'Trenitalia', 'Italo', 'Telepass', 'Autostrade', 'FlixBus', //
    'Ryanair', 'easyJet', 'Uber',
  ],
  'fuori': [
    "McDonald's", 'Burger King', 'KFC', 'Autogrill', 'Old Wild West', 'Roadhouse', 'La Piadineria', 'Deliveroo', //
    'Glovo', 'Just Eat',
  ],
  'persona': [
    'Zara',
    'H&M',
    'OVS',
    'Decathlon',
    'Primark',
    'Intimissimi',
    'Calzedonia',
    'Tezenis',
    'Kiko',
    'Sephora',
    'Benetton', //
    'Bershka', 'Geox', 'Zalando', 'Vinted',
  ],
};

/// Le cose, dall'inizio della parola: «pizz» vale per pizza, pizze e pizzeria. Con \b in fondo la parola è quella.
const _cose = {
  'alimentari':
      r'spesa\b|supermercat|alimentar|pane\b|panific|panett|fornaio|latte\b|uova\b|frutta|verdur|ortofrutt|fruttivend|'
      r'macell|carne\b|pesce\b|pescher|salum|prosciutt|formagg|parmigian|mozzarell|pasta\b|riso\b|biscott|mercato\b|enotec|'
      r'gastronom',
  'casa':
      r'vernic|pittur|imbianc|piastrell|colla\b|cement|malta\b|stucc|silicon|cartongess|intonac|matton|sabbia\b|vit[ei]\b|'
      r'tassell|bullon|chiod|trapan|martell|pennell|sega\b|ferrament|idraulic|elettricist|murator|falegnam|fabbro|serrament|'
      r'giardin|legno\b|legname|pannell|mensol|scaffal|mobil[ei]\b|armadi|divano|materass|tend[ae]\b|tappet|lampad|led\b|'
      r'farett|interruttor|pres[ae]\b|port[ae]\b|finestr|cavi\b|cavo\b|tub[oi]\b|raccord|rubinett|sanitar|doccia\b|lavandin|caldaia|condizionator|'
      r'climatizzator|stufa|pellet|lavatric|lavastovigl|frigo|aspirapolver|pentol|padell|affitto|mutuo|condomini|terriccio|'
      r'pulizie\b|carta da parati',
  'bollette': r'bollett|luce\b|gas\b|utenz|internet\b|fibra\b|tari\b|acquedott|ricarica telefon',
  'abbonamenti': r'abbonament|canone\b',
  'trasporti':
      r'pieno\b|benzin|gasolio|diesel\b|gpl\b|metano\b|carburant|riforniment|distributor|pedaggi|autostrad|casell|parchegg|sosta\b|'
      r'tren[oi]\b|autobus|bus\b|metropolitan|tram\b|taxi|traghett|aere[oi]\b|vol[oi]\b|meccanic|gommist|carrozzer|carrozzier|'
      r'gomme\b|pneumatic|tagliando|revisione\b(?! cald)|bollo auto|assicurazione (?:auto|moto)|autolavagg',
  'fuori':
      r'bar\b|caffe\b|cappuccin|colazion|brioche|cornett|pranz|cen[ae]\b|aperitiv|spritz|pizz|ristorant|trattoria|osteri|'
      r'gelat|kebab|sushi|hamburger|panin|piadin|mensa\b|pub\b|birr[ae]\b|birreri|pasticceri|cocktail',
  'salute':
      r'farmaci|parafarmaci|medicin|medic[oa]\b|dottor|dentist|visita\b(?! (?:guidat|al |a ))|analisi\b|esami\b|ticket\b|'
      r'oculist|ottico\b|occhiali|lenti\b|fisioterap|psicolog|dermatolog|ginecolog|pediatr|ospedal|vaccin|cerott',
  'persona':
      r'parrucchier|barbier|estetist|vestit|abbigliament|scarp[ae]\b|magli[ae]\b|magliett|maglion|pantalon|jeans|giacc|'
      r'camici|felp[ae]\b|calz[ei]\b|calzin|intimo\b|cappott|profum|cosmetic|palestra|piscina|(?:cura|igiene) personale',
};

final _negoziDi = {
  for (final MapEntry(:key, :value) in _negozi.entries)
    key: RegExp('(?:^|[^a-z0-9])(?:${value.map((n) => RegExp.escape(liscia(n))).join('|')})(?![a-z0-9])'),
};
final _coseDi = {for (final MapEntry(:key, :value) in _cose.entries) key: RegExp('\\b(?:$value)')};
final _nomi = {
  for (final nomi in _negozi.values)
    for (final n in nomi) liscia(n): n,
};
