// Lance la suite e2e de apps/mobile dans Chrome, contre le Supabase distant.
// À lancer depuis la racine : `dart run tool/e2e.dart`, ou un seul fichier :
// `dart run tool/e2e.dart smoke_test.dart`. `--config=<chemin>` vise un autre
// fichier que config/e2e.json.
//
// Hors de tool/check.dart : la suite touche le réseau. Il faut chromedriver sur le
// port 4444 et le fichier de config, ignoré par git.
//
// Dart pur, sans dépendance. Les parties pures sont testées dans
// apps/mobile/test/e2e_runner_test.dart.
import 'dart:io';

const _app = 'apps/mobile';
const _dir = 'integration_test';
const _defaultConfig = 'config/e2e.json';
const _chromedriver = 'http://localhost:4444/status';

/// Les scénarios parmi [paths] : les `*_test.dart` posés directement dans
/// integration_test/, jamais ceux de support/. Chemins relatifs à apps/mobile, triés.
List<String> discoverTargets(Iterable<String> paths) {
  final targets = <String>[];
  for (final path in paths) {
    final target = normalizeTarget(path);
    if (target != null) targets.add(target);
  }
  return targets..sort();
}

/// Le chemin de [arg] relatif à apps/mobile, ou null si ce n'est pas un scénario.
/// Accepte un chemin depuis la racine, depuis apps/mobile, ou un nom de fichier seul.
String? normalizeTarget(String arg) {
  var path = arg.replaceAll(r'\', '/');
  if (path.startsWith('./')) path = path.substring(2);
  if (path.startsWith('$_app/')) path = path.substring(_app.length + 1);
  if (!path.contains('/')) path = '$_dir/$path';
  final parts = path.split('/');
  if (parts.length != 2 || parts.first != _dir || !parts.last.endsWith('_test.dart')) return null;
  return path;
}

/// Les arguments de la ligne de commande : `--config=<chemin>` et des fichiers.
({String config, List<String> files}) parseArgs(List<String> args) {
  var config = _defaultConfig;
  final files = <String>[];
  for (final arg in args) {
    if (arg.startsWith('--config=')) {
      config = arg.substring('--config='.length);
    } else if (arg.startsWith('-')) {
      throw FormatException('Option inconnue : $arg. Seule --config=<chemin> existe.');
    } else {
      files.add(arg);
    }
  }
  return (config: config, files: files);
}

/// Les arguments de `flutter drive` pour [target], lancé depuis apps/mobile.
/// [configPath] doit être absolu : la commande ne tourne pas depuis la racine.
List<String> driveArgs(String target, String configPath) => [
      'drive',
      '-d',
      'web-server',
      '--browser-name=chrome',
      '--browser-dimension=375,812',
      '--driver=test_driver/integration_test.dart',
      '--target=$target',
      '--dart-define-from-file=$configPath',
    ];

/// Le bilan affiché à la fin.
String summary(Map<String, bool> results) {
  final green = [for (final e in results.entries) if (e.value) e.key];
  final red = [for (final e in results.entries) if (!e.value) e.key];
  return [
    'Verts (${green.length}) : ${green.isEmpty ? 'aucun' : green.join(', ')}',
    'Rouges (${red.length}) : ${red.isEmpty ? 'aucun' : red.join(', ')}',
  ].join('\n');
}

Future<bool> _chromedriverResponds() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
  try {
    final response = await (await client.getUrl(Uri.parse(_chromedriver))).close();
    await response.drain<void>();
    return response.statusCode == 200;
  } on Object {
    return false;
  } finally {
    client.close(force: true);
  }
}

Never _stop(String message) {
  stderr.writeln(message);
  exit(1);
}

Future<void> main(List<String> arguments) async {
  final ({String config, List<String> files}) args;
  try {
    args = parseArgs(arguments);
  } on FormatException catch (e) {
    _stop(e.message);
  }

  if (!Directory('$_app/$_dir').existsSync()) {
    _stop('Lance ce script depuis la racine du dépôt : $_app/$_dir est introuvable.');
  }

  final config = File(args.config).absolute;
  if (!config.existsSync()) {
    _stop('Fichier de config introuvable : ${config.path}. Copie config/e2e.example.json '
        'en config/e2e.json et remplis-le, ou passe --config=<chemin>.');
  }

  final List<String> targets;
  if (args.files.isEmpty) {
    targets = discoverTargets(Directory('$_app/$_dir')
        .listSync()
        .whereType<File>()
        .map((f) => f.path.replaceAll(Platform.pathSeparator, '/')));
    if (targets.isEmpty) _stop('Aucun scénario *_test.dart dans $_app/$_dir.');
  } else {
    targets = [];
    for (final file in args.files) {
      final target = normalizeTarget(file);
      if (target == null || !File('$_app/$target').existsSync()) {
        _stop('Scénario introuvable : $file. Donne un fichier *_test.dart de $_app/$_dir.');
      }
      targets.add(target);
    }
  }

  if (!await _chromedriverResponds()) {
    _stop('chromedriver ne répond pas sur le port 4444. Lance-le dans un autre terminal : '
        '`chromedriver --port=4444`, puis relance ce script.');
  }

  final results = <String, bool>{};
  for (final target in targets) {
    stdout.writeln('\n== $target');
    // Le scénario suivant part même après un échec : le bilan les liste tous.
    final process = await Process.start(
      'flutter',
      driveArgs(target, config.path),
      workingDirectory: _app,
      mode: ProcessStartMode.inheritStdio,
      runInShell: Platform.isWindows,
    );
    results[target] = await process.exitCode == 0;
  }

  stdout.writeln('\n${summary(results)}');
  if (results.containsValue(false)) exit(1);
  stdout.writeln('\nTout est vert.');
}
