import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/circle_member.dart';
import 'package:vca_circle/src/domain/usecases/set_phone_shared.dart';
import 'package:vca_circle/src/presentation/circle_members_section.dart';
import 'package:vca_circle/src/presentation/my_phone_section.dart';
import 'package:vca_shared/vca_shared.dart';

void main() {
  const careRecipientId = 'c1';

  Widget buildSection({
    required ReadMyPhone readMyPhone,
    required SaveMyPhone saveMyPhone,
    required SetPhoneShared setPhoneShared,
    bool phoneShared = false,
  }) =>
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MyPhoneSection(
              careRecipientId: careRecipientId,
              phoneShared: phoneShared,
              readMyPhone: readMyPhone,
              saveMyPhone: saveMyPhone,
              setPhoneShared: setPhoneShared,
            ),
          ),
        ),
      );

  Widget buildMembersSection({
    required List<CircleMember> members,
    required String currentProfileId,
    required ReadMyPhone readMyPhone,
    required SaveMyPhone saveMyPhone,
    required SetPhoneShared setPhoneShared,
  }) =>
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CircleMembersSection(
              careRecipientId: careRecipientId,
              careRecipientName: 'Simone',
              currentProfileId: currentProfileId,
              listCircleMembers: ({required careRecipientId}) async => Result.ok(members),
              readMyPhone: readMyPhone,
              saveMyPhone: saveMyPhone,
              setPhoneShared: setPhoneShared,
            ),
          ),
        ),
      );

  testWidgets('1. l aidant principal voit Mon téléphone, la case SOS décochée, et le numéro lu s affiche', (tester) async {
    final joined = DateTime.utc(2026, 12, 1);
    await tester.pumpWidget(
      buildMembersSection(
        members: [
          CircleMember(
            id: 'm1',
            profileId: 'p1',
            role: CircleMemberRole.principal,
            joinedAt: joined,
            phoneSharedWithElder: false,
          ),
        ],
        currentProfileId: 'p1',
        readMyPhone: () async => const Result.ok('0612345678'),
        saveMyPhone: (_) async => const Result.ok(null),
        setPhoneShared: ({required careRecipientId, required shared}) async =>
            Result.err(const AppError(AppErrorCode.unexpected, '')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Mon téléphone'), findsOneWidget);
    expect(find.text('0612345678'), findsOneWidget);
    final checkbox = tester.widget<CheckboxListTile>(
      find.widgetWithText(CheckboxListTile, "Mon proche peut m'appeler avec le bouton SOS"),
    );
    expect(checkbox.value, isFalse);
  });

  testWidgets('2. un simple membre ne voit ni le champ ni la case', (tester) async {
    final joined = DateTime.utc(2026, 12, 1);
    await tester.pumpWidget(
      buildMembersSection(
        members: [
          CircleMember(
            id: 'm1',
            profileId: 'p1',
            role: CircleMemberRole.membre,
            joinedAt: joined,
          ),
        ],
        currentProfileId: 'p1',
        readMyPhone: () async => const Result.ok('0612345678'),
        saveMyPhone: (_) async => const Result.ok(null),
        setPhoneShared: ({required careRecipientId, required shared}) async =>
            Result.err(const AppError(AppErrorCode.unexpected, '')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'Mon téléphone'), findsNothing);
    expect(find.text("Mon proche peut m'appeler avec le bouton SOS"), findsNothing);
  });

  testWidgets(
    '3. cocher la case appelle setPhoneShared avec true, reste cochée, et confirme ; décocher appelle avec false',
    (tester) async {
      final calls = <bool>[];
      String? sharedCareRecipientId;

      await tester.pumpWidget(
        buildSection(
          phoneShared: false,
          readMyPhone: () async => const Result.ok(null),
          saveMyPhone: (_) async => const Result.ok(null),
          setPhoneShared: ({required careRecipientId, required shared}) async {
            sharedCareRecipientId = careRecipientId;
            calls.add(shared);
            return Result.ok(
              CircleMember(
                id: 'm1',
                profileId: 'p1',
                role: CircleMemberRole.principal,
                joinedAt: DateTime.utc(2026),
                phoneSharedWithElder: shared,
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      final tileFinder = find.widgetWithText(CheckboxListTile, "Mon proche peut m'appeler avec le bouton SOS");
      expect(tester.widget<CheckboxListTile>(tileFinder).value, isFalse);

      // Cocher
      await tester.tap(tileFinder);
      await tester.pumpAndSettle();

      expect(calls, [true]);
      expect(sharedCareRecipientId, 'c1');
      expect(tester.widget<CheckboxListTile>(tileFinder).value, isTrue);
      expect(find.text('Partage enregistré.'), findsOneWidget);

      // Décocher
      await tester.tap(tileFinder);
      await tester.pumpAndSettle();

      expect(calls, [true, false]);
      expect(sharedCareRecipientId, 'c1');
      expect(tester.widget<CheckboxListTile>(tileFinder).value, isFalse);
      expect(find.text('Partage retiré.'), findsOneWidget);
    },
  );

  testWidgets('4. enregistrer un numéro valide appelle save et affiche le numéro normalisé', (tester) async {
    String? savedArg;
    await tester.pumpWidget(
      buildSection(
        phoneShared: false,
        readMyPhone: () async => const Result.ok(null),
        saveMyPhone: (phone) async {
          savedArg = phone;
          return const Result.ok('0612345678');
        },
        setPhoneShared: ({required careRecipientId, required shared}) async =>
            Result.err(const AppError(AppErrorCode.unexpected, '')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Mon téléphone'), ' 06 12 34 56 78 ');
    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer mon téléphone'));
    await tester.pumpAndSettle();

    expect(savedArg, ' 06 12 34 56 78 ');
    expect(find.widgetWithText(TextField, 'Mon téléphone'), findsOneWidget);
    final field = tester.widget<TextField>(find.widgetWithText(TextField, 'Mon téléphone'));
    expect(field.controller?.text, '0612345678');
    expect(find.text('Numéro enregistré.'), findsOneWidget);
  });

  testWidgets("5. un numéro invalide affiche la phrase d'erreur claire", (tester) async {
    await tester.pumpWidget(
      buildSection(
        phoneShared: false,
        readMyPhone: () async => const Result.ok(null),
        saveMyPhone: (phone) async => const Result.err(
          AppError(
            AppErrorCode.validation,
            'Numéro de téléphone invalide. Écris les 10 chiffres, par exemple 06 12 34 56 78.',
          ),
        ),
        setPhoneShared: ({required careRecipientId, required shared}) async =>
            Result.err(const AppError(AppErrorCode.unexpected, '')),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Mon téléphone'), '123');
    await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer mon téléphone'));
    await tester.pumpAndSettle();

    expect(
      find.text('Numéro de téléphone invalide. Écris les 10 chiffres, par exemple 06 12 34 56 78.'),
      findsOneWidget,
    );
  });

  testWidgets('6. une erreur d enregistrement du partage affiche sa phrase et laisse la case dans son état d origine', (tester) async {
    await tester.pumpWidget(
      buildSection(
        phoneShared: false,
        readMyPhone: () async => const Result.ok(null),
        saveMyPhone: (_) async => const Result.ok(null),
        setPhoneShared: ({required careRecipientId, required shared}) async => const Result.err(
          AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça."),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tileFinder = find.widgetWithText(CheckboxListTile, "Mon proche peut m'appeler avec le bouton SOS");
    expect(tester.widget<CheckboxListTile>(tileFinder).value, isFalse);

    await tester.tap(tileFinder);
    await tester.pumpAndSettle();

    expect(find.text("Tu n'as pas le droit de faire ça."), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(tileFinder).value, isFalse);
  });

  testWidgets('7. le chargement du numéro ne remplace pas une saisie en cours', (tester) async {
    final completer = Completer<Result<String?>>();
    await tester.pumpWidget(
      buildSection(
        phoneShared: false,
        readMyPhone: () => completer.future,
        saveMyPhone: (_) async => const Result.ok(null),
        setPhoneShared: ({required careRecipientId, required shared}) async =>
            Result.err(const AppError(AppErrorCode.unexpected, '')),
      ),
    );
    await tester.pump();

    await tester.enterText(find.widgetWithText(TextField, 'Mon téléphone'), '0611223344');
    completer.complete(const Result.ok('0612345678'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.widgetWithText(TextField, 'Mon téléphone'));
    expect(field.controller?.text, '0611223344');
  });

  testWidgets(
    '8. cocher le partage sans numéro enregistré affiche le rappel, qui disparaît à l enregistrement et ne revient pas au décochage',
    (tester) async {
      await tester.pumpWidget(
        buildSection(
          phoneShared: false,
          readMyPhone: () async => const Result.ok(null),
          saveMyPhone: (_) async => const Result.ok('0612345678'),
          setPhoneShared: ({required careRecipientId, required shared}) async => Result.ok(
            CircleMember(
              id: 'm1',
              profileId: 'p1',
              role: CircleMemberRole.principal,
              joinedAt: DateTime.utc(2026),
              phoneSharedWithElder: shared,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      const reminder = 'Renseigne ton numéro pour que le bouton SOS fonctionne.';
      expect(find.text(reminder), findsNothing);

      final tileFinder = find.widgetWithText(CheckboxListTile, "Mon proche peut m'appeler avec le bouton SOS");

      // Cocher la case
      await tester.tap(tileFinder);
      await tester.pumpAndSettle();

      expect(find.text(reminder), findsOneWidget);

      // Saisir 0612345678 et enregistrer
      await tester.enterText(find.widgetWithText(TextField, 'Mon téléphone'), '0612345678');
      await tester.tap(find.widgetWithText(FilledButton, 'Enregistrer mon téléphone'));
      await tester.pumpAndSettle();

      expect(find.text(reminder), findsNothing);

      // Décocher la case
      await tester.tap(tileFinder);
      await tester.pumpAndSettle();

      expect(find.text(reminder), findsNothing);
    },
  );
}
