import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_invitation.dart';
import '../repositories/circle_invitation_repository.dart';

typedef ListPendingInvitations = Future<Result<List<CircleInvitation>>> Function({required String careRecipientId});

/// Les invitations en attente du cercle d'une personne aidée, la plus récente en
/// premier. Une invitation expirée n'en fait plus partie, même si la base la rend.
ListPendingInvitations makeListPendingInvitations({
  required CircleInvitationRepository repository,
  DateTime Function() now = DateTime.now,
}) => ({required String careRecipientId}) async {
  final res = await repository.listOpenInvitations(careRecipientId: careRecipientId);
  final at = now();
  return res.when(
    ok: (list) => Result.ok(
      [
        for (final i in list)
          if (i.isPendingAt(at)) i,
      ]..sort(_compare),
    ),
    err: (error) => Result.err(error),
  );
};

/// `sort` n'est pas stable : l'identifiant fixe l'ordre de deux invitations créées au même instant.
int _compare(CircleInvitation a, CircleInvitation b) {
  final byDate = b.createdAt.compareTo(a.createdAt);
  return byDate != 0 ? byDate : a.id.compareTo(b.id);
}
