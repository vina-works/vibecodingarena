import 'dart:async';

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

class _HangingDirectCallPlatform implements CallPlatform {
  final dialerCalls = <String>[];

  @override
  Future<bool> hasCallPermission() async => true;

  @override
  Future<bool> requestCallPermission() async => true;

  @override
  Future<void> placeDirectCall(String number) => Completer<void>().future;

  @override
  Future<void> openDialer(String number) async {
    dialerCalls.add(number);
  }
}

class _FailingMethodsCallPlatform implements CallPlatform {
  @override
  Future<bool> hasCallPermission() async => true;

  @override
  Future<bool> requestCallPermission() async => true;

  @override
  Future<void> placeDirectCall(String number) async {
    throw const SosCallException('Échec direct');
  }

  @override
  Future<void> openDialer(String number) async {
    throw const SosCallException('Échec dialer');
  }
}

class _MissingPluginCallPlatform implements CallPlatform {
  @override
  Future<bool> hasCallPermission() async => true;

  @override
  Future<bool> requestCallPermission() async => true;

  @override
  Future<void> placeDirectCall(String number) async {
    throw const SosCallException('Canal absent');
  }

  @override
  Future<void> openDialer(String number) async {
    throw const SosCallException('Canal absent');
  }
}

class _AbsentChannelCallPlatform implements CallPlatform {
  @override
  Future<bool> hasCallPermission() async {
    throw const SosCallException("L'appel n'a pas pu se lancer.");
  }

  @override
  Future<bool> requestCallPermission() async {
    throw const SosCallException("L'appel n'a pas pu se lancer.");
  }

  @override
  Future<void> placeDirectCall(String number) async {
    throw const SosCallException("L'appel n'a pas pu se lancer.");
  }

  @override
  Future<void> openDialer(String number) async {
    throw const SosCallException("L'appel n'a pas pu se lancer.");
  }
}

void main() {
  group('dialableSosNumber', () {
    test(
      'nettoie les espaces, points, tirets et parenthèses en gardant le +',
      () {
        expect(dialableSosNumber('06 12 34 56 78'), '0612345678');
        expect(dialableSosNumber('+33 6.12.34.56.78'), '+33612345678');
        expect(dialableSosNumber('(06) 12-34-56-78'), '0612345678');
      },
    );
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

    test(
      'autorisation déjà accordée : appel direct sans ouvrir le clavier',
      () async {
        final platform = _FakeCallPlatform(hasPermission: true);
        final placeCall = makePlaceSosCall(platform: platform);

        final result = await placeCall(contact);

        expect(result, isA<Ok<SosCallOutcome>>());
        expect((result as Ok<SosCallOutcome>).value, SosCallOutcome.called);
        expect(platform.directCalls, ['0612345678']);
        expect(platform.dialerCalls, isEmpty);
        expect(platform.requestPermissionCalls, 0);
      },
    );

    test(
      'refusée puis accordée à la demande : appel direct après demande',
      () async {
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
      },
    );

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

    test(
      'le canal échoue partout : le message dit quel numéro composer',
      () async {
        final platform = _FakeCallPlatform(
          hasPermission: true,
          shouldFailWith: const SosCallException("L'appel a échoué."),
        );
        final placeCall = makePlaceSosCall(platform: platform);

        final result = await placeCall(contact);

        expect(result, isA<Err<SosCallOutcome>>());
        // Le message du canal est technique : on garde une phrase unique, avec le
        // numéro, pour que l'appel reste possible en le composant à la main.
        expect(
          (result as Err<SosCallOutcome>).error.message,
          "L'appel n'a pas pu se lancer. Compose le 0612345678 à la main.",
        );
      },
    );

    test(
      'numéro vide : rend Result.err sans toucher à la plateforme',
      () async {
        final platform = _FakeCallPlatform(hasPermission: true);
        final placeCall = makePlaceSosCall(platform: platform);

        final result = await placeCall(
          const SosContact(name: 'Jeanne', phone: ' '),
        );

        expect(result, isA<Err<SosCallOutcome>>());
        expect(
          (result as Err<SosCallOutcome>).error.message,
          "Ce numéro n'est pas valide. Demande à ta famille de le corriger.",
        );
        expect(platform.hasPermissionCalls, 0);
        expect(platform.requestPermissionCalls, 0);
        expect(platform.directCalls, isEmpty);
        expect(platform.dialerCalls, isEmpty);
      },
    );

    test(
      'appel direct ne répond pas dans le délai : repli vers le composeur',
      () async {
        final platform = _HangingDirectCallPlatform();
        final placeCall = makePlaceSosCall(
          platform: platform,
          timeout: const Duration(milliseconds: 50),
        );

        final result = await placeCall(contact);

        expect(result, isA<Ok<SosCallOutcome>>());
        expect(
          (result as Ok<SosCallOutcome>).value,
          SosCallOutcome.dialerOpened,
        );
        expect(platform.dialerCalls, ['0612345678']);
      },
    );

    test(
      'les deux méthodes échouent : invite à composer à la main avec le bon numéro',
      () async {
        final platform = _FailingMethodsCallPlatform();
        final placeCall = makePlaceSosCall(
          platform: platform,
          timeout: const Duration(milliseconds: 50),
        );

        final result = await placeCall(contact);

        expect(result, isA<Err<SosCallOutcome>>());
        expect(
          (result as Err<SosCallOutcome>).error.message,
          "L'appel n'a pas pu se lancer. Compose le 0612345678 à la main.",
        );
      },
    );

    test(
      'canal absent sur web et tablettes : message contient le numéro et invite à composer',
      () async {
        final platform = _MissingPluginCallPlatform();
        final placeCall = makePlaceSosCall(platform: platform);

        final result = await placeCall(contact);

        expect(result, isA<Err<SosCallOutcome>>());
        final message = (result as Err<SosCallOutcome>).error.message;
        expect(message, contains('0612345678'));
        expect(message, contains('Compose le 0612345678 à la main.'));
        expect(message, isNot(contains('Réessaie')));
      },
    );

    test(
      'canal absent dès la permission : le message donne quand même le numéro',
      () async {
        final platform = _AbsentChannelCallPlatform();
        final placeCall = makePlaceSosCall(platform: platform);

        final result = await placeCall(contact);

        expect(result, isA<Err<SosCallOutcome>>());
        expect(
          (result as Err<SosCallOutcome>).error.message,
          "L'appel n'a pas pu se lancer. Compose le 0612345678 à la main.",
        );
      },
    );
  });
}
