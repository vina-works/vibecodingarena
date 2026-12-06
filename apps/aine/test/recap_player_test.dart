import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_aine/recap_player.dart';
import 'package:vca_aine/speech.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_journal/vca_journal.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeGetDailyRecap {
  _FakeGetDailyRecap(this.result, {this.nextResult});

  Result<DailyRecap> result;
  final Result<DailyRecap>? nextResult;
  Completer<Result<DailyRecap>>? pending;
  int calls = 0;
  String? lastCareRecipientId;
  DateTime? lastDay;

  Future<Result<DailyRecap>> call({
    required String careRecipientId,
    required DateTime day,
  }) {
    calls++;
    lastCareRecipientId = careRecipientId;
    lastDay = day;
    final nextResult = this.nextResult;
    return pending?.future ??
        Future.value(calls > 1 && nextResult != null ? nextResult : result);
  }
}

class _FakeSpeech implements SpeechSynthesizer {
  int speakCalls = 0;
  int stopCalls = 0;
  String? spokenText;
  AppError? speakError;
  AppError? stopError;
  final completers = <Completer<Result<void>>>[];

  @override
  Future<Result<void>> speak(String text) {
    speakCalls++;
    spokenText = text;
    final error = speakError;
    if (error != null) return Future.value(Result.err(error));
    final completer = Completer<Result<void>>();
    completers.add(completer);
    return completer.future;
  }

  @override
  Future<Result<void>> stop() {
    stopCalls++;
    final error = stopError;
    return Future.value(
      error == null ? const Result.ok(null) : Result.err(error),
    );
  }
}

class _FakeListTodayAgenda {
  _FakeListTodayAgenda(this.result);

  Result<List<AgendaEntry>> result;
  int calls = 0;

  Future<Result<List<AgendaEntry>>> call({required String careRecipientId}) {
    calls++;
    return Future.value(result);
  }
}

AgendaEntry _visit() => AgendaEntry(
  registrationId: 'inscription-1',
  title: 'Visite de Marie',
  startsAt: DateTime(2026, 12, 6, 15, 30),
  endsAt: DateTime(2026, 12, 6, 16, 30),
  location: null,
  isVisit: true,
);

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

JournalEntry _entry({
  String content = 'Promenade au jardin',
  String? mood,
  String? meal,
  DateTime? day,
}) {
  final entryDay = day ?? _today();
  return JournalEntry(
    id: 'entree-1',
    careRecipientId: 'proche-1',
    content: content,
    mood: mood,
    meal: meal,
    entryDate: entryDay,
    createdAt: entryDay.add(const Duration(hours: 12)),
  );
}

DailyRecap _recap([List<JournalEntry>? entries, DateTime? day]) {
  final recapDay = day ?? _today();
  return DailyRecap(
    careRecipientId: 'proche-1',
    day: recapDay,
    entries:
        entries ?? [_entry(mood: 'Contente', meal: 'Soupe', day: recapDay)],
  );
}

Future<void> _pump(
  WidgetTester tester,
  _FakeGetDailyRecap getDailyRecap,
  _FakeSpeech speech, {
  bool settle = true,
  _FakeListTodayAgenda? agenda,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: RecapPlayer(
            careRecipientId: 'proche-1',
            getDailyRecap: getDailyRecap.call,
            speech: speech,
            listTodayAgenda: agenda?.call,
          ),
        ),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

void main() {
  testWidgets('un seul très gros bouton, sans liste ni champ', (tester) async {
    final getDailyRecap = _FakeGetDailyRecap(Result.ok(_recap()));
    await _pump(tester, getDailyRecap, _FakeSpeech());

    expect(find.text('Écouter'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Écouter');
    expect(tester.getSize(button).height, greaterThanOrEqualTo(SimoneTaille.senior.cible));
    expect(tester.getSize(button).width, greaterThanOrEqualTo(400));
    expect(find.byType(ListView), findsNothing);
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(TextField), findsNothing);
    // Comme le bouton « Écouter ma journée » de la maquette : la flèche de lecture dans un
    // disque vert foncé.
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    final label = tester.widget<Text>(find.text('Écouter'));
    expect(label.style?.fontSize, 34);
    expect(label.style?.fontWeight, FontWeight.bold);
    expect(getDailyRecap.calls, 1);
    expect(getDailyRecap.lastCareRecipientId, 'proche-1');
  });

  testWidgets("le bouton reprend le style « Écouter » de la maquette : pilule claire, disque vert", (
    tester,
  ) async {
    final getDailyRecap = _FakeGetDailyRecap(Result.ok(_recap()));
    final speech = _FakeSpeech();
    await _pump(tester, getDailyRecap, speech);

    final scheme = Theme.of(tester.element(find.text('Écouter'))).colorScheme;
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    final style = button.style!;
    expect(style.backgroundColor?.resolve({}), scheme.surfaceContainerLowest);
    expect(style.foregroundColor?.resolve({}), scheme.onSurface);
    final shape = style.shape?.resolve({});
    expect(shape, isA<StadiumBorder>());
    expect((shape! as StadiumBorder).side, BorderSide(color: scheme.onSurface, width: 3));
    final disc = tester.widget<DecoratedBox>(
      find.ancestor(of: find.byIcon(Icons.play_arrow), matching: find.byType(DecoratedBox)).first,
    );
    expect((disc.decoration as BoxDecoration).color, scheme.primary);
    expect((disc.decoration as BoxDecoration).shape, BoxShape.circle);
    expect(tester.widget<Icon>(find.byIcon(Icons.play_arrow)).color, scheme.onPrimary);

    // Pendant la lecture, le fond passe au vert sauge, comme le bouton enfoncé de la maquette.
    await tester.tap(find.text('Écouter'));
    await tester.pump();
    final playing = tester.widget<FilledButton>(find.byType(FilledButton)).style!;
    expect(playing.backgroundColor?.resolve({}), scheme.primaryContainer);
    speech.completers.single.complete(const Result.ok(null));
    await tester.pumpAndSettle();
  });

  testWidgets('texte agrandi à 200 % sur 320 px : « Réécouter » se lit en entier', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final speech = _FakeSpeech();
    await _pump(tester, _FakeGetDailyRecap(Result.ok(_recap())), speech);
    await tester.tap(find.text('Écouter'));
    await tester.pump();
    speech.completers.single.complete(const Result.ok(null));
    await tester.pumpAndSettle();

    expect(find.text('Réécouter'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final paragraph = tester.renderObject<RenderParagraph>(find.text('Réécouter'));
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(paragraph.size.height, lessThan(34 * 2 * 1.6));
  });

  testWidgets('Écouter prononce le récap puis propose Réécouter', (
    tester,
  ) async {
    final getDailyRecap = _FakeGetDailyRecap(Result.ok(_recap()));
    final speech = _FakeSpeech();
    await _pump(tester, getDailyRecap, speech);

    await tester.tap(find.text('Écouter'));
    await tester.pump();

    expect(getDailyRecap.calls, 2);
    expect(speech.speakCalls, 1);
    expect(
      speech.spokenText,
      'Voici votre journée. Promenade au jardin. Votre humeur : Contente. '
      'Votre repas : Soupe.',
    );
    expect(find.text('Arrêter'), findsOneWidget);
    expect(find.byIcon(Icons.stop), findsOneWidget);

    speech.completers.single.complete(const Result.ok(null));
    await tester.pumpAndSettle();
    expect(find.text('Réécouter'), findsOneWidget);
    expect(find.byIcon(Icons.replay), findsOneWidget);
  });

  testWidgets('un récap de la veille est rechargé avant la lecture', (
    tester,
  ) async {
    final today = _today();
    final yesterday = today.subtract(const Duration(days: 1));
    final getDailyRecap = _FakeGetDailyRecap(
      Result.ok(
        _recap([
          _entry(content: 'Nouvelle de la veille', day: yesterday),
        ], yesterday),
      ),
      nextResult: Result.ok(
        _recap([_entry(content: 'Nouvelle du jour', day: today)], today),
      ),
    );
    final speech = _FakeSpeech();
    await _pump(tester, getDailyRecap, speech);

    await tester.tap(find.text('Écouter'));
    await tester.pumpAndSettle();

    expect(getDailyRecap.calls, 2);
    expect(speech.speakCalls, 1);
    expect(speech.spokenText, 'Voici votre journée. Nouvelle du jour.');
  });

  testWidgets('chaque tap relit le récap et prononce une nouvelle ajoutée', (
    tester,
  ) async {
    final getDailyRecap = _FakeGetDailyRecap(
      Result.ok(_recap([_entry(content: 'Promenade au jardin')])),
    );
    final speech = _FakeSpeech();
    await _pump(tester, getDailyRecap, speech);

    getDailyRecap.result = Result.ok(
      _recap([
        _entry(content: 'Promenade au jardin'),
        _entry(content: 'Nouvelle publiée à 15 h'),
      ]),
    );
    await tester.tap(find.text('Écouter'));
    await tester.pumpAndSettle();

    expect(getDailyRecap.calls, 2);
    expect(speech.spokenText, contains('Nouvelle publiée à 15 h'));
  });

  testWidgets('pendant le chargement, le bouton est désactivé', (tester) async {
    final getDailyRecap = _FakeGetDailyRecap(Result.ok(_recap()));
    getDailyRecap.pending = Completer<Result<DailyRecap>>();
    await _pump(tester, getDailyRecap, _FakeSpeech(), settle: false);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.bySemanticsLabel('Chargement'), findsOneWidget);
    expect(find.text('Préparation'), findsOneWidget);
    expect(find.text('Écouter'), findsNothing);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Préparation'),
    );
    expect(button.onPressed, isNull);

    getDailyRecap.pending!.complete(Result.ok(_recap()));
    await tester.pumpAndSettle();
    expect(find.text('Écouter'), findsOneWidget);
  });

  testWidgets('une erreur de chargement est en français et Réessayer relance', (
    tester,
  ) async {
    // Le message du journal est écrit pour les aidants (tutoiement) : le récap
    // affiche sa propre phrase, au vouvoiement.
    const packageMessage = "Le journal n'a pas pu se charger. Réessaie.";
    const message = "Votre récap n'a pas pu se charger. Réessayez.";
    final getDailyRecap = _FakeGetDailyRecap(
      const Result.err(AppError(AppErrorCode.unexpected, packageMessage)),
    );
    await _pump(tester, getDailyRecap, _FakeSpeech());

    expect(find.text(message), findsOneWidget);
    expect(find.text(packageMessage), findsNothing);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.text('Écouter'), findsNothing);

    getDailyRecap.result = Result.ok(_recap());
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(getDailyRecap.calls, 2);
    expect(find.text(message), findsNothing);
    expect(find.text('Réessayer'), findsNothing);
    expect(find.text('Écouter'), findsOneWidget);
  });

  testWidgets("Arrêter puis Réécouter ignore la fin de l'ancienne lecture", (
    tester,
  ) async {
    final speech = _FakeSpeech();
    await _pump(tester, _FakeGetDailyRecap(Result.ok(_recap())), speech);

    await tester.tap(find.text('Écouter'));
    await tester.pump();
    await tester.tap(find.text('Arrêter'));
    await tester.pumpAndSettle();

    expect(speech.stopCalls, 1);
    expect(find.text('Réécouter'), findsOneWidget);

    await tester.tap(find.text('Réécouter'));
    await tester.pump();
    expect(speech.speakCalls, 2);
    expect(find.text('Arrêter'), findsOneWidget);

    speech.completers[0].complete(const Result.ok(null));
    await tester.pump();
    expect(find.text('Arrêter'), findsOneWidget);
    expect(find.text('Réécouter'), findsNothing);

    speech.completers[1].complete(const Result.ok(null));
    await tester.pumpAndSettle();
    expect(find.text('Réécouter'), findsOneWidget);
  });

  testWidgets('quitter pendant une lecture arrête la voix', (tester) async {
    final speech = _FakeSpeech();
    await _pump(tester, _FakeGetDailyRecap(Result.ok(_recap())), speech);

    await tester.tap(find.text('Écouter'));
    await tester.pump();
    expect(find.text('Arrêter'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());

    expect(speech.stopCalls, 1);
  });

  testWidgets('une erreur de synthèse est expliquée sans perdre le bouton', (
    tester,
  ) async {
    const message = "La voix n'est pas disponible. Réessayez.";
    final speech = _FakeSpeech()
      ..speakError = const AppError(AppErrorCode.unexpected, message);
    await _pump(tester, _FakeGetDailyRecap(Result.ok(_recap())), speech);

    await tester.tap(find.text('Écouter'));
    await tester.pumpAndSettle();

    expect(find.text(message), findsOneWidget);
    expect(find.text('Écouter'), findsOneWidget);
    expect(find.text('Arrêter'), findsNothing);
  });

  testWidgets("un récap vide prononce qu'il n'y a rien de nouveau", (
    tester,
  ) async {
    final speech = _FakeSpeech();
    await _pump(
      tester,
      _FakeGetDailyRecap(Result.ok(_recap(const []))),
      speech,
    );

    await tester.tap(find.text('Écouter'));
    await tester.pump();

    expect(
      speech.spokenText,
      "Aujourd'hui, rien de nouveau n'a été publié. Reposez-vous bien.",
    );
  });

  testWidgets("une visite du jour est lue avec les nouvelles", (tester) async {
    final speech = _FakeSpeech();
    final agenda = _FakeListTodayAgenda(Result.ok([_visit()]));
    await _pump(
      tester,
      _FakeGetDailyRecap(Result.ok(_recap(const []))),
      speech,
      agenda: agenda,
    );

    await tester.tap(find.text('Écouter'));
    await tester.pump();

    expect(agenda.calls, 2);
    expect(
      speech.spokenText,
      'Voici votre journée. Visite de Marie, à 15 heures 30.',
    );
  });

  testWidgets(
    "si les nouvelles ne se chargent pas, l'agenda est quand même lu",
    (tester) async {
      final speech = _FakeSpeech();
      final agenda = _FakeListTodayAgenda(Result.ok([_visit()]));
      await _pump(
        tester,
        _FakeGetDailyRecap(
          const Result.err(AppError(AppErrorCode.unexpected, 'Panne.')),
        ),
        speech,
        agenda: agenda,
      );

      expect(find.text('Réessayer'), findsNothing);
      await tester.tap(find.text('Écouter'));
      await tester.pump();

      expect(
        speech.spokenText,
        'Voici votre journée. Visite de Marie, à 15 heures 30.',
      );
    },
  );

  testWidgets(
    "si l'agenda ne se charge pas, les nouvelles sont quand même lues",
    (tester) async {
      final speech = _FakeSpeech();
      final agenda = _FakeListTodayAgenda(
        const Result.err(AppError(AppErrorCode.unexpected, 'Panne.')),
      );
      await _pump(
        tester,
        _FakeGetDailyRecap(Result.ok(_recap())),
        speech,
        agenda: agenda,
      );

      await tester.tap(find.text('Écouter'));
      await tester.pump();

      expect(
        speech.spokenText,
        'Voici votre journée. Promenade au jardin. Votre humeur : Contente. Votre repas : Soupe.',
      );
    },
  );

  testWidgets('si rien ne se charge, on propose de réessayer', (tester) async {
    final agenda = _FakeListTodayAgenda(
      const Result.err(AppError(AppErrorCode.unexpected, 'Panne.')),
    );
    await _pump(
      tester,
      _FakeGetDailyRecap(
        const Result.err(AppError(AppErrorCode.unexpected, 'Panne.')),
      ),
      _FakeSpeech(),
      agenda: agenda,
    );

    expect(find.text('Réessayer'), findsOneWidget);
  });
}
