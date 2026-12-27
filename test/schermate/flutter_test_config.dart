import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Con i caratteri veri: quelli dei test sono quadrati larghi, e una scritta che ci sta davvero sembrerebbe uscire.
Future<void> testExecutable(FutureOr<void> Function() prove) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const caratteri = {
    'IBM Plex Sans': ['IBMPlexSans-Regular', 'IBMPlexSans-Medium', 'IBMPlexSans-SemiBold'],
    'IBM Plex Mono': ['IBMPlexMono-Regular', 'IBMPlexMono-Medium'],
    'Schibsted Grotesk': ['SchibstedGrotesk-Bold'],
  };
  for (final MapEntry(key: famiglia, value: file) in caratteri.entries) {
    final carica = FontLoader(famiglia);
    for (final f in file) {
      carica.addFont(_leggi('assets/fonts/$f.ttf'));
    }
    await carica.load();
  }
  // Le frecce del calendario sono di Material, e stanno in Flutter
  final flutter = Platform.environment['FLUTTER_ROOT'];
  if (flutter != null) {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(_leggi('$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'))).load();
  }
  await prove();
}

Future<ByteData> _leggi(String file) async => ByteData.sublistView(await File(file).readAsBytes());
