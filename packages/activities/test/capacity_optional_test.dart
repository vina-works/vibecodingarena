import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/src/domain/entities/managed_activity.dart';
import 'package:vca_activities/src/presentation/activity_labels.dart';

ManagedActivity _activity({int? capacity, String type = 'association', int registered = 3}) => ManagedActivity(
      id: 'a-1',
      organizationId: 'o-1',
      organizationName: 'Structure',
      organizationType: type,
      title: 'Atelier',
      description: '',
      startsAt: DateTime.utc(2026, 12, 20, 14),
      endsAt: DateTime.utc(2026, 12, 20, 16),
      location: 'Salle',
      capacity: capacity,
      registeredCount: registered,
      theme: 'Culture et spectacle',
      photos: const [],
      createdAt: DateTime.utc(2026, 12, 5),
    );

void main() {
  group('places facultatives', () {
    test('sans nombre de places, il n\'y a pas de places restantes à calculer', () {
      expect(_activity(capacity: null).remainingSeats, isNull);
    });

    test('avec des places, les places restantes ne changent pas', () {
      expect(_activity(capacity: 15).remainingSeats, 12);
      expect(_activity(capacity: 2).remainingSeats, 0);
    });

    test('capacityLabel dit « places non communiquées » quand la source n\'en donne pas', () {
      expect(capacityLabel(null), 'places non communiquées');
      expect(capacityLabel(1), '1 place');
      expect(capacityLabel(12), '12 places');
    });
  });

  group('types de structure importés', () {
    test('chaque type a son libellé, sans retomber sur « Association »', () {
      expect(_activity(type: 'office_tourisme').organizationTypeLabel, 'Office de tourisme');
      expect(_activity(type: 'collectivite').organizationTypeLabel, 'Collectivité');
      expect(_activity(type: 'lieu_culturel').organizationTypeLabel, 'Lieu culturel');
      expect(_activity(type: 'mediatheque').organizationTypeLabel, 'Médiathèque');
      expect(_activity(type: 'autre').organizationTypeLabel, 'Structure');
      expect(_activity(type: 'association').organizationTypeLabel, 'Association');
      expect(_activity(type: 'mairie').organizationTypeLabel, 'Mairie');
    });
  });
}
