import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_member.dart';
import '../repositories/care_recipient_repository.dart';

typedef IsPrincipal = Future<Result<bool>> Function(String careRecipientId);

/// Vrai quand le profil connecté est l'aidant principal de la personne aidée : il a le rôle
/// `principal` et a rejoint le cercle (une invitation en attente ne compte pas). Même règle
/// que `TaskRepository.isPrincipal` : l'écran s'en sert pour montrer ou cacher une action
/// réservée à l'aidant principal, la base reste la barrière (RLS).
///
/// Sans session, la réponse est « non » (comme `CanSeeEquityCounter`). Une erreur de lecture du
/// cercle est rendue telle quelle, jamais prise pour « non » : l'appelant ne doit pas deviner
/// le rôle. [currentUserId] vient de la composition : le domain ne connaît pas la session.
IsPrincipal makeIsPrincipal({
  required CareRecipientRepository repository,
  required String? Function() currentUserId,
}) =>
    (String careRecipientId) async {
      final userId = currentUserId();
      if (userId == null || userId.isEmpty) return const Result.ok(false);
      final members = await repository.listCircleMembers(careRecipientId: careRecipientId);
      return members.when(
        ok: (list) => Result.ok(list.any(
          (m) => m.profileId == userId && m.role == CircleMemberRole.principal && !m.isPending,
        )),
        err: (error) => Result.err(error),
      );
    };
