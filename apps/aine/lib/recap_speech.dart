import 'package:vca_journal/vca_journal.dart';

/// Le texte unique à prononcer, sans mise en page ni information à lire.
String buildRecapSpeech(DailyRecap recap) {
  if (recap.isEmpty) {
    return "Aujourd'hui, rien de nouveau n'a été publié. Reposez-vous bien.";
  }
  final parts = <String>['Voici votre journée.'];
  for (final entry in recap.entries) {
    final content = _sentence(entry.content);
    final mood = entry.mood?.trim();
    final meal = entry.meal?.trim();
    if (content != null) parts.add(content);
    if (mood != null && mood.isNotEmpty) {
      parts.add(_sentence('Votre humeur : $mood')!);
    }
    if (meal != null && meal.isNotEmpty) {
      parts.add(_sentence('Votre repas : $meal')!);
    }
  }
  return parts.join(' ');
}

String? _sentence(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  return RegExp(r'[.!?…]$').hasMatch(trimmed) ? trimmed : '$trimmed.';
}
