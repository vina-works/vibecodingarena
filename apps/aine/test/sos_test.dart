import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/sos/call_platform.dart';
import 'package:vca_aine/sos/place_sos_call.dart';
import 'package:vca_aine/sos/sos_contact.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeCallPlatform implements CallPlatform {
  _FakeCallPlatform({
    this.hasPermission = false,
    this.permissionGrantedOnRequest = false,
    this.shouldFailWith,
  });

  bool hasPermission;
  bool permissionGrantedOnRequest;
  SosCallException? shouldFailWith;

  int hasPermissionCalls = 0;
  int requestPermissionCalls = 0;
  final directCalls = <String>[];
  final dialerCalls = <String>[];

  @override
  Future<bool> hasCallPermission() async {
    hasPermissionCalls++;
    if (shouldFailWith != null) throw shouldFailWith!;
    return hasPermission;
  }

  @override
  Future<bool> requestCallPermission() async {
    requestPermissionCalls++;
    if (shouldFailWith != null) throw shouldFailWith!;
    return permissionGrantedOnRequest;
  }

  @override
  Future<void> placeDirectCall(String number) async {
    if (shouldFailWith != null) throw shouldFailWith!;
    directCalls.add(number);
  }

  @override
  Future<void> openDialer(String number) async {
    if (shouldFailWith != null) throw shouldFailWith!;
    dialerCalls.add(number);
  }
}

void main() {
  group('dialableSosNumber', () {
    test('nettoie les espaces, points, tirets et parenthèses en gardant le +', () {
      expect(dialableSosNumber('06 12 34 56 78'), '0612345678');
      expect(dialableSosNumber('+33 6.12.34.56.78'), '+33612345678');
      expect(dialableSosNumber('(06) 12-34-56-78'), '0612345678');
    });
  });

  group('sosContactFromRows', () {
    test('rend null quand la liste de lignes est vide', () {
      expect(sosContactFromRows([]), isNull);
    });

    test('rend le contact quand le nom et le numéro sont présents', () {
      final contact = sosContactFromRows([
        {'name': 'Jeanne', 'phone': '06 12 34 56 78'},
      ]);
      expect(contact, isNotNull);
      expect(contact?.name, 'Jeanne');
      expect(contact?.phone, '06 12 34 56 78');
    });

    test('rend null si le numéro est blanc ou vide', () {
      expect(
        sosContactFromRows([
          {'name': 'Jeanne', 'phone': '   '},
        ]),
        isNull,
      );
      expect(
        sosContactFromRows([
          {'name': 'Jeanne', 'phone': ''},
        ]),
        isNull,
      );
      expect(
        sosContactFromRows([
          {'name': 'Jeanne', 'phone': null},
        ]),
        isNull,
      );
    });

    test('rend "Ton aidant" si le nom est blanc, vide ou nul', () {
      final contactBlank = sosContactFromRows([
        {'name': '   ', 'phone': '06 12 34 56 78'},
      ]);
      expect(contactBlank?.name, 'Ton aidant');
      expect(contactBlank?.phone, '06 12 34 56 78');

      final contactEmpty = sosContactFromRows([
        {'name': '', 'phone': '06 12 34 56 78'},
      ]);
      expect(contactEmpty?.name, 'Ton aidant');

      final contactNull = sosContactFromRows([
        {'name': null, 'phone': '06 12 34 56 78'},
      ]);
      expect(contactNull?.name, 'Ton aidant');
    });
  });

  group('makePlaceSosCall', () {
    const contact = SosContact(name: 'Jeanne', phone: '06 12 34 56 78');

    test('autorisation déjà accordée : appel direct sans ouvrir le clavier', () async {
      final platform = _FakeCallPlatform(hasPermission: true);
      final placeCall = makePlaceSosCall(platform: platform);

      final result = await placeCall(contact);

      expect(result, isA<Ok<SosCallOutcome>>());
      expect((result as Ok<SosCallOutcome>).value, SosCallOutcome.called);
      expect(platform.directCalls, ['0612345678']);
      expect(platform.dialerCalls, isEmpty);
      expect(platform.requestPermissionCalls, 0);
    });

    test('refusée puis accordée à la demande : appel direct après demande', () async {
      final platform = _FakeCallPlatform(
        hasPermission: false,
        permissionGrantedOnRequest: true,
      );
      final placeCall = makePlaceSosCall(platform: platform);

      final result = await placeCall(contact);

      expect(result, isA<Ok<SosCallOutcome>>());
      expect((result as Ok<SosCallOutcome>).value, SosCallOutcome.called);
      expect(platform.requestPermissionCalls, 1);
      expect(platform.directCalls, ['0612345678']);
      expect(platform.dialerCalls, isEmpty);
    });

    test('refusée deux fois : ouvre le composeur sans appel direct', () async {
      final platform = _FakeCallPlatform(
        hasPermission: false,
        permissionGrantedOnRequest: false,
      );
      final placeCall = makePlaceSosCall(platform: platform);

      final result = await placeCall(contact);

      expect(result, isA<Ok<SosCallOutcome>>());
      expect((result as Ok<SosCallOutcome>).value, SosCallOutcome.dialerOpened);
      expect(platform.requestPermissionCalls, 1);
      expect(platform.dialerCalls, ['0612345678']);
      expect(platform.directCalls, isEmpty);
    });

    test('le faux lève SosCallException : rend Result.err avec le même message', () async {
      final platform = _FakeCallPlatform(
        hasPermission: true,
        shouldFailWith: const SosCallException("L'appel a échoué."),
      );
      final placeCall = makePlaceSosCall(platform: platform);

      final result = await placeCall(contact);

      expect(result, isA<Err<SosCallOutcome>>());
      expect(
        (result as Err<SosCallOutcome>).error.message,
        "L'appel a échoué.",
      );
    });

    test('numéro vide : rend Result.err sans toucher à la plateforme', () async {
      final platform = _FakeCallPlatform(hasPermission: true);
      final placeCall = makePlaceSosCall(platform: platform);

      final result = await placeCall(const SosContact(name: 'Jeanne', phone: ' '));

      expect(result, isA<Err<SosCallOutcome>>());
      expect(
        (result as Err<SosCallOutcome>).error.message,
        "Ce numéro n'est pas valide. Demande à ta famille de le corriger.",
      );
      expect(platform.hasPermissionCalls, 0);
      expect(platform.requestPermissionCalls, 0);
      expect(platform.directCalls, isEmpty);
      expect(platform.dialerCalls, isEmpty);
    });
  });
}
