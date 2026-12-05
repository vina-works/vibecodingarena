// Vérification complète du monorepo : analyse, tests de chaque package et de chaque app,
// puis scénarios d'acceptance. À lancer depuis la racine : `dart run tool/check.dart`.
import 'dart:io';

Future<int> run(String label, String dir, String cmd, List<String> args) async {
  stdout.writeln('\n== $label');
  final p = await Process.start(
    cmd,
    args,
    workingDirectory: dir,
    mode: ProcessStartMode.inheritStdio,
    runInShell: Platform.isWindows,
  );
  return p.exitCode;
}

Future<void> main() async {
  final failures = <String>[];

  if (await run('flutter analyze', '.', 'flutter', ['analyze']) != 0) {
    failures.add('flutter analyze');
  }

  for (final parent in ['packages', 'apps']) {
    final dirs = Directory(parent).listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final d in dirs) {
      final path = d.path.replaceAll(Platform.pathSeparator, '/');
      if (!Directory('$path/test').existsSync()) continue;
      // Un package en Dart pur (sans Flutter) se teste avec `dart test`.
      final pure = !File('$path/pubspec.yaml').readAsStringSync().contains('flutter:');
      final code = pure
          ? await run('$path : dart test', path, 'dart', ['test'])
          : await run('$path : flutter test', path, 'flutter', ['test']);
      if (code != 0) failures.add('$path : tests');
      if (Directory('$path/acceptance').existsSync()) {
        final acc = await run('$path : acceptance', path, 'flutter', ['test', 'acceptance']);
        if (acc != 0) failures.add('$path : acceptance');
      }
    }
  }

  if (failures.isNotEmpty) {
    stderr.writeln('\nÉchecs : ${failures.join(', ')}');
    exit(1);
  }
  stdout.writeln('\nTout est vert.');
}
