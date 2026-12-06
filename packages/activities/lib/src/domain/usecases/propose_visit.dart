import 'package:vca_shared/vca_shared.dart';

import '../repositories/visit_repository.dart';

typedef ProposeVisit =
    Future<Result<void>> Function({
      required String careRecipientId,
      required DateTime startsAt,
      required DateTime endsAt,
      String message,
      String? location,
    });

/// Propose une visite à la personne aidée : elle naît `proposee`, jamais
/// imposée. Ces règles sont celles de la base (`propose_visit`), en un peu plus
/// strict : une fin égale au début est refusée ici. On les vérifie pour
/// répondre sans réseau ; la base reste la barrière.
ProposeVisit makeProposeVisit({
  required VisitRepository repository,
  DateTime Function() now = DateTime.now,
}) =>
    ({
      required String careRecipientId,
      required DateTime startsAt,
      required DateTime endsAt,
      String message = '',
      String? location,
    }) async {
      AppError invalid(String text) => AppError(AppErrorCode.validation, text);
      final cleanMessage = message.trim();
      final cleanLocation = (location ?? '').trim();
      if (careRecipientId.isEmpty) {
        return Result.err(
          invalid("Choisis d'abord ton proche dans l'onglet Cercle."),
        );
      }
      if (!startsAt.isAfter(now())) {
        return Result.err(invalid('La visite doit commencer plus tard.'));
      }
      if (!endsAt.isAfter(startsAt)) {
        return Result.err(invalid('La visite doit finir après son début.'));
      }
      if (cleanMessage.runes.length > 500) {
        return Result.err(
          invalid('Le message de la visite fait 500 caractères au plus.'),
        );
      }
      if (cleanLocation.isNotEmpty &&
          (cleanLocation.runes.length < 2 || cleanLocation.runes.length > 200)) {
        return Result.err(invalid('Le lieu fait de 2 à 200 caractères.'));
      }
      return repository.proposeVisit(
        careRecipientId: careRecipientId,
        startsAt: startsAt,
        endsAt: endsAt,
        message: cleanMessage,
        location: cleanLocation.isEmpty ? null : cleanLocation,
      );
    };
