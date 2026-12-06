import 'package:flutter/services.dart';

/// Ce que l'app demande au téléphone. Un faux la remplace dans les tests.
abstract interface class CallPlatform {
  Future<bool> hasCallPermission();
  Future<bool> requestCallPermission();
  Future<void> placeDirectCall(String number);
  Future<void> openDialer(String number);
}

/// Le téléphone n'a pas pu lancer l'appel. Le [message] est montré tel quel.
class SosCallException implements Exception {
  const SosCallException(this.message);

  final String message;

  @override
  String toString() => 'SosCallException: $message';
}

/// Implémentation Android, par le canal `works.vina.vibecodingarena.aine/call`.
/// Sur une plateforme sans appel (web, bureau), elle lève [SosCallException].
class MethodChannelCallPlatform implements CallPlatform {
  const MethodChannelCallPlatform([
    this.channel = const MethodChannel('works.vina.vibecodingarena.aine/call'),
  ]);

  final MethodChannel channel;

  Future<T?> _invoke<T>(String method, [dynamic arguments]) async {
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw SosCallException(
        e.message ?? "L'appel n'a pas pu se lancer. Réessayez.",
      );
    } on MissingPluginException {
      throw const SosCallException(
        "L'appel n'a pas pu se lancer. Réessayez.",
      );
    }
  }

  @override
  Future<bool> hasCallPermission() async {
    final result = await _invoke<bool>('hasCallPermission');
    return result ?? false;
  }

  @override
  Future<bool> requestCallPermission() async {
    final result = await _invoke<bool>('requestCallPermission');
    return result ?? false;
  }

  @override
  Future<void> placeDirectCall(String number) async {
    await _invoke<void>('placeDirectCall', {'number': number});
  }

  @override
  Future<void> openDialer(String number) async {
    await _invoke<void>('openDialer', {'number': number});
  }
}
