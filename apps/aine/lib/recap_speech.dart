import 'package:vca_activities/vca_activities.dart';
import 'package:vca_journal/vca_journal.dart';

/// Le texte unique à prononcer, sans mise en page ni information à lire.
/// `agenda` est ce qui est prévu aujourd'hui (activités et visites acceptées) :
/// il se lit avant les nouvelles publiées.
String buildRecapSpeech(
  DailyRecap recap, {
  List<AgendaEntry> agenda = const [],
}) {
  if (recap.isEmpty && agenda.isEmpty) {
    return "Aujourd'hui, rien de nouveau n'a été publié. Reposez-vous bien.";
  }
  final parts = <String>['Voici votre journée.'];
  for (final entry in agenda) {
    parts.add(_agendaSentence(entry));
  }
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

/// « Visite de Marie, à 15 heures 30. » : l'heure se dit en toutes lettres, la
/// voix de synthèse lit mal « 15h30 ».
String _agendaSentence(AgendaEntry entry) {
  final hour = entry.startsAt.hour;
  final minutes = entry.startsAt.minute;
  final hours = hour == 0 || hour == 1 ? '$hour heure' : '$hour heures';
  final time = minutes == 0
      ? hours
      : '$hours ${minutes.toString().padLeft(2, '0')}';
  final location = entry.location?.trim();
  final where = location == null || location.isEmpty ? '' : ', $location';
  // Le titre vient du personnel ou d'un import : une ponctuation finale
  // doublerait celle de la phrase (« Loto !, à 15 heures »).
  final title = entry.title.trim().replaceAll(RegExp(r'\s*[.!?…]+$'), '');
  return _sentence('$title, à $time$where')!;
}

String? _sentence(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  return RegExp(r'[.!?…]$').hasMatch(trimmed) ? trimmed : '$trimmed.';
}
