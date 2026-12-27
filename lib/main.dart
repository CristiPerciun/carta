import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'accesso/sessione.dart';
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Chi è entrato si legge prima del primo disegno: se no il segno dell'avvio lascerebbe il posto a un attimo di nero
  final app = ProviderContainer();
  await app.read(sessioneProvider.future).then((_) {}, onError: (_) {});
  runApp(UncontrolledProviderScope(container: app, child: const App()));
}
