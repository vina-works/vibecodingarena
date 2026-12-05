import 'package:vca_shared/vca_shared.dart';

import '../entities/circle_member.dart';
import '../repositories/care_recipient_repository.dart';

typedef ListCircleMembers = Future<Result<List<CircleMember>>> Function({required String careRecipientId});

/// Les membres du cercle d'une personne aidée : le `principal` d'abord, puis par nom.
/// Un membre sans nom lisible passe après ceux qui en ont un.
ListCircleMembers makeListCircleMembers({required CareRecipientRepository repository}) =>
    ({required String careRecipientId}) async {
      final res = await repository.listCircleMembers(careRecipientId: careRecipientId);
      return res.when(
        ok: (members) => Result.ok([...members]..sort(_compare)),
        err: (error) => Result.err(error),
      );
    };

int _compare(CircleMember a, CircleMember b) {
  final byRole = a.role.index.compareTo(b.role.index);
  if (byRole != 0) return byRole;
  final nameA = _sortKey(a.name);
  final nameB = _sortKey(b.name);
  if (nameA != nameB) {
    if (nameA == null) return 1;
    if (nameB == null) return -1;
    return nameA.compareTo(nameB);
  }
  // `sort` n'est pas stable : l'identifiant fixe l'ordre des homonymes d'un affichage à l'autre.
  return a.id.compareTo(b.id);
}

/// `compareTo` compare des codes de caractères : sans ce repli, « Émile » passerait après « Zoé ».
const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'î': 'i', 'ï': 'i', 'í': 'i', 'ô': 'o', 'ö': 'o', 'ó': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', //
  'ú': 'u', 'ÿ': 'y', 'ñ': 'n', 'œ': 'oe', 'æ': 'ae',
};

String? _sortKey(String? name) =>
    name?.toLowerCase().split('').map((c) => _accents[c] ?? c).join();
