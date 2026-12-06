import 'package:vca_journal/vca_journal.dart';

/// Le texte unique à prononcer, sans mise en page ni information à lire.
String buildRecapSpeech(DailyRecap recap) {
  if (recap.isEmpty) {
    return "Aujourd'hui, rien de nouveau n'a été publié. Repose-toi bien.";
  }
  final parts = <String>['Voici ta journée.'];
  for (final entry in recap.entries) {
    final content = _sentence(entry.content);
    final mood = entry.mood?.trim();
    final meal = entry.meal?.trim();
    if (content != null) parts.add(content);
    if (mood != null && mood.isNotEmpty) {
      parts.add(_sentence('Ton humeur : $mood')!);
    }
    if (meal != null && meal.isNotEmpty) {
      parts.add(_sentence('Ton repas : $meal')!);
    }
  }
  return parts.join(' ');
}

String? _sentence(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  return RegExp(r'[.!?…]$').hasMatch(trimmed) ? trimmed : '$trimmed.';
}
