import 'package:vca_shared/vca_shared.dart';

import 'call_platform.dart';
import 'sos_contact.dart';

enum SosCallOutcome { called, dialerOpened }

typedef PlaceSosCall = Future<Result<SosCallOutcome>> Function(SosContact contact);

/// Un appui : appel direct si l'autorisation est là (ou accordée maintenant),
/// clavier d'appel prérempli sinon.
PlaceSosCall makePlaceSosCall({
  required CallPlatform platform,
  Duration timeout = const Duration(seconds: 10),
}) =>
    (SosContact contact) async {
      final dialable = dialableSosNumber(contact.phone);
      if (dialable.isEmpty) {
        return const Result.err(
          AppError(
            AppErrorCode.unexpected,
            "Ce numéro n'est pas valide. Demandez à votre famille de le corriger.",
          ),
        );
      }

      final failureMessage =
          "L'appel n'a pas pu se lancer. Composez le $dialable à la main.";

      try {
        var permitted = false;
        try {
          permitted = await platform.hasCallPermission().timeout(timeout);
          if (!permitted) {
            permitted = await platform.requestCallPermission().timeout(timeout);
          }
        } catch (_) {
          // Canal absent (web, tablette) ou permission qui ne répond pas :
          // on ne renonce pas, on passe au composeur d'appel.
          permitted = false;
        }

        if (permitted) {
          try {
            await platform.placeDirectCall(dialable).timeout(timeout);
            return const Result.ok(SosCallOutcome.called);
          } catch (_) {
            // L'appel direct ne répond pas dans le délai ou échoue :
            // repli vers le composeur d'appel.
          }
        }

        try {
          await platform.openDialer(dialable).timeout(timeout);
          return const Result.ok(SosCallOutcome.dialerOpened);
        } catch (_) {
          return Result.err(
            AppError(AppErrorCode.unexpected, failureMessage),
          );
        }
      } on SosCallException catch (e) {
        return Result.err(
          AppError(AppErrorCode.unexpected, e.message),
        );
      } catch (_) {
        return Result.err(
          AppError(
            AppErrorCode.unexpected,
            failureMessage,
          ),
        );
      }
    };
