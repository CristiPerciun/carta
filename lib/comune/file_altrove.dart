import 'file.dart';

// Fuori dal web non c'è ancora da dove prenderli. L'app nativa metterà qui la fotocamera del telefono.
Future<FileScelto?> prendiFile({bool fotocamera = false}) async =>
    throw const ErroreFile('Qui non si possono ancora scegliere foto e documenti.');
