import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/phone_sharing.dart';
import 'package:vca_circle/src/presentation/sos_phone_section.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux accès en mémoire : le numéro du compte et son choix de partage.
class _FakeSos {
  _FakeSos({this.phone, this.isPrincipal = true, this.shared = false});

  String? phone;
  bool isPrincipal;
  bool shared;
  AppError? loadError;
  AppError? savePhoneError;
  AppError? shareError;
  final savedPhones = <String>[];
  final sharedCalls = <(String, bool)>[];

  SosPhoneAccess access() => SosPhoneAccess(
        getMyPhone: () async {
          final error = loadError;
          return error == null ? Result.ok(phone) : Result.err(error);
        },
        updateMyPhone: (value) async {
          savedPhones.add(value);
          final error = savePhoneError;
          if (error != null) return Result.err(error);
          phone = value.trim().isEmpty ? null : value.replaceAll(' ', '');
          return const Result.ok(null);
        },
        getMyPhoneSharing: ({required careRecipientId}) async {
          final error = loadError;
          return error == null
              ? Result.ok(PhoneSharing(isPrincipal: isPrincipal, shared: shared))
              : Result.err(error);
        },
        setPhoneSharedWithElder: ({required careRecipientId, required shared}) async {
          sharedCalls.add((careRecipientId, shared));
          final error = shareError;
          if (error != null) return Result.err(error);
          this.shared = shared;
          return const Result.ok(null);
        },
      );
}

Future<void> _launch(WidgetTester tester, _FakeSos sos) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [
            SosPhoneSection(
              careRecipientId: 'proche-1',
              careRecipientName: 'Simone',
              access: sos.access(),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _phoneField = find.widgetWithText(TextField, 'Mon téléphone');
final _shareSwitch = find.widgetWithText(SwitchListTile, 'Simone peut m\'appeler avec le bouton SOS');

void main() {
  testWidgets('un simple membre ne voit pas le réglage', (tester) async {
    await _launch(tester, _FakeSos(isPrincipal: false));

    expect(find.text('Bouton SOS de Simone'), findsNothing);
    expect(_phoneField, findsNothing);
  });

  testWidgets("l'aidant principal voit son numéro et le partage décoché", (tester) async {
    await _launch(tester, _FakeSos(phone: '0612345678'));

    expect(find.text('Bouton SOS de Simone'), findsOneWidget);
    expect(tester.widget<TextField>(_phoneField).controller!.text, '0612345678');
    expect(tester.widget<SwitchListTile>(_shareSwitch).value, isFalse);
  });

  testWidgets('enregistrer le numéro le confirme par une phrase', (tester) async {
    final sos = _FakeSos();
    await _launch(tester, sos);

    await tester.enterText(_phoneField, '06 12 34 56 78');
    await tester.tap(find.text('Enregistrer mon numéro'));
    await tester.pumpAndSettle();

    expect(sos.savedPhones, ['06 12 34 56 78']);
    expect(find.text('Ton numéro est enregistré.'), findsOneWidget);
  });

  testWidgets('un numéro refusé affiche la phrase et garde la saisie', (tester) async {
    const message = 'Écris un numéro de téléphone valide, par exemple 06 12 34 56 78 ou +33 6 12 34 56 78.';
    final sos = _FakeSos()..savePhoneError = const AppError(AppErrorCode.validation, message);
    await _launch(tester, sos);

    await tester.enterText(_phoneField, '12345');
    await tester.tap(find.text('Enregistrer mon numéro'));
    await tester.pumpAndSettle();

    expect(find.text(message), findsOneWidget);
    expect(find.text('Ton numéro est enregistré.'), findsNothing);
    expect(tester.widget<TextField>(_phoneField).controller!.text, '12345');
  });

  testWidgets('cocher le partage l\'enregistre pour ce cercle et le confirme', (tester) async {
    final sos = _FakeSos(phone: '0612345678');
    await _launch(tester, sos);

    await tester.tap(_shareSwitch);
    await tester.pumpAndSettle();

    expect(sos.sharedCalls, [('proche-1', true)]);
    expect(tester.widget<SwitchListTile>(_shareSwitch).value, isTrue);
    expect(find.text('Simone pourra t\'appeler avec le bouton SOS.'), findsOneWidget);
  });

  testWidgets('un partage refusé par la base remet le choix et explique', (tester) async {
    const message = "Ton choix n'a pas pu être enregistré. Réessaie.";
    final sos = _FakeSos(phone: '0612345678')..shareError = const AppError(AppErrorCode.unexpected, message);
    await _launch(tester, sos);

    await tester.tap(_shareSwitch);
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(_shareSwitch).value, isFalse);
    expect(find.text(message), findsOneWidget);
  });

  testWidgets('partagé sans numéro, la section dit quoi faire', (tester) async {
    await _launch(tester, _FakeSos(shared: true));

    expect(find.text('Enregistre ton numéro pour que le bouton SOS puisse t\'appeler.'), findsOneWidget);
  });

  testWidgets('un chargement en échec propose de réessayer', (tester) async {
    const message = "Ton numéro n'a pas pu se charger. Réessaie.";
    final sos = _FakeSos(phone: '0612345678')..loadError = const AppError(AppErrorCode.unexpected, message);
    await _launch(tester, sos);

    expect(find.text(message), findsOneWidget);

    sos.loadError = null;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text(message), findsNothing);
    expect(tester.widget<TextField>(_phoneField).controller!.text, '0612345678');
  });

  testWidgets("après l'enregistrement, le champ montre le numéro tel qu'il est gardé", (tester) async {
    final sos = _FakeSos();
    await _launch(tester, sos);

    await tester.enterText(_phoneField, '06 12 34 56 78');
    await tester.tap(find.text('Enregistrer mon numéro'));
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(_phoneField).controller!.text, '0612345678');
  });

  testWidgets("cocher sans numéro le note et rappelle de l'enregistrer", (tester) async {
    final sos = _FakeSos();
    await _launch(tester, sos);

    await tester.tap(_shareSwitch);
    await tester.pumpAndSettle();

    expect(find.text("C'est noté. Enregistre aussi ton numéro pour que Simone puisse t'appeler."), findsOneWidget);
    expect(find.text("Simone pourra t'appeler avec le bouton SOS."), findsNothing);
  });
}
