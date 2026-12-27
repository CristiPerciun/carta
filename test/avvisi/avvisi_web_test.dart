// N5 e N6 fuori da Flutter: web/sw.js e web/index.html sono JavaScript, e le loro prove stanno in avvisi_web.mjs.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final node = Process.runSync(Platform.isWindows ? 'where' : 'which', ['node']).exitCode == 0;

  test('N5 e N6 · un avviso si mostra una volta sola, e toccandolo si va alla pagina giusta', () async {
    final esito = await Process.run('node', ['test/avvisi/avvisi_web.mjs']);
    expect(esito.exitCode, 0, reason: '${esito.stdout}${esito.stderr}');
    expect('${esito.stdout}', allOf(contains('ok  N5'), contains('ok  N6')));
  }, skip: node ? false : 'serve Node');
}
