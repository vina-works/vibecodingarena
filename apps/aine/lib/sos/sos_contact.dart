import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../elder_error_message.dart';

/// L'aidant principal que le bouton SOS appelle.
class SosContact {
  const SosContact({required this.name, required this.phone});

  final String name;
  final String phone;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SosContact &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          phone == other.phone;

  @override
  int get hashCode => name.hashCode ^ phone.hashCode;

  @override
  String toString() => 'SosContact(name: $name, phone: $phone)';
}

/// Lit le numéro SOS du compte connecté.
typedef GetSosContact = Future<Result<SosContact?>> Function();

/// Transforme les lignes rendues par `my_sos_contact()` en contact, ou null
/// si la fonction n'a rien rendu (aucun numéro partagé).
SosContact? sosContactFromRows(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) return null;
  final first = rows.first;
  final phoneRaw = first['phone'];
  if (phoneRaw == null) return null;
  final phone = phoneRaw.toString().trim();
  if (phone.isEmpty) return null;

  final nameRaw = first['name'];
  final nameTrimmed = nameRaw == null ? '' : nameRaw.toString().trim();
  // En minuscules : le nom se lit dans « Vous appelez … ».
  final name = nameTrimmed.isEmpty ? 'votre aidant' : nameTrimmed;

  return SosContact(name: name, phone: phone);
}

/// Le numéro tel qu'on le passe au composeur : sans espaces, points, tirets ni
/// parenthèses, en gardant le `+` initial.
String dialableSosNumber(String raw) => raw.replaceAll(RegExp(r'[^0-9+]'), '');

/// Appelle `my_sos_contact()` et rend le contact, ou null.
Future<Result<SosContact?>> fetchSosContact(SupabaseClient client) async {
  if (client.auth.currentUser == null) {
    return const Result.err(
      AppError(AppErrorCode.unauthenticated, sessionExpiredMessage),
    );
  }
  try {
    final data = await client.rpc('my_sos_contact');
    final rows = data is List
        ? data.map((row) => (row as Map).cast<String, dynamic>()).toList()
        : <Map<String, dynamic>>[];
    return Result.ok(sosContactFromRows(rows));
  } catch (_) {
    return const Result.err(
      AppError(
        AppErrorCode.unexpected,
        "Le numéro de votre famille n'a pas pu se charger. Réessayez.",
      ),
    );
  }
}

/// Le numéro tel qu'on l'écrit sous le bouton : un numéro français par paires
/// de chiffres (`06 12 34 56 78`, `+33 6 12 34 56 78`), tout autre format tel
/// qu'enregistré.
String readableSosNumber(String raw) {
  final dialable = dialableSosNumber(raw);
  String pairs(String digits) => [
    for (var i = 0; i < digits.length; i += 2) digits.substring(i, i + 2),
  ].join(' ');
  if (RegExp(r'^0\d{9}$').hasMatch(dialable)) return pairs(dialable);
  if (RegExp(r'^\+33\d{9}$').hasMatch(dialable)) {
    return '+33 ${dialable[3]} ${pairs(dialable.substring(4))}';
  }
  return raw.trim();
}
