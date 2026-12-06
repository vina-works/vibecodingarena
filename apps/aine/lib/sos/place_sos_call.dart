import 'package:vca_shared/vca_shared.dart';

import 'call_platform.dart';
import 'sos_contact.dart';

enum SosCallOutcome { called, dialerOpened }

typedef PlaceSosCall = Future<Result<SosCallOutcome>> Function(SosContact contact);

/// Un appui : appel direct si l'autorisation est là (ou accordée maintenant),
/// clavier d'appel prérempli sinon.
PlaceSosCall makePlaceSosCall({required CallPlatform platform}) =>
    (SosContact contact) async {
      final dialable = dialableSosNumber(contact.phone);
      if (dialable.isEmpty) {
        return const Result.err(
          AppError(
            AppErrorCode.unexpected,
            "Ce numéro n'est pas valide. Demande à ta famille de le corriger.",
          ),
        );
      }

      try {
        var permitted = await platform.hasCallPermission();
        if (!permitted) {
          permitted = await platform.requestCallPermission();
        }

        if (permitted) {
          await platform.placeDirectCall(dialable);
          return const Result.ok(SosCallOutcome.called);
        } else {
          await platform.openDialer(dialable);
          return const Result.ok(SosCallOutcome.dialerOpened);
        }
      } on SosCallException catch (e) {
        return Result.err(
          AppError(AppErrorCode.unexpected, e.message),
        );
      } catch (_) {
        return const Result.err(
          AppError(
            AppErrorCode.unexpected,
            "L'appel n'a pas pu se lancer. Réessaie.",
          ),
        );
      }
    };
