/// Statut de présence pointé par la structure organisatrice après inscription.
enum AttendanceStatus {
  venu('venu', 'Venu'),
  pasVenu('pas_venu', 'Pas venu');

  const AttendanceStatus(this.sqlValue, this.label);

  final String sqlValue;
  final String label;

  static AttendanceStatus? fromName(String? value) {
    if (value == null) return null;
    for (final status in AttendanceStatus.values) {
      if (status.sqlValue == value) return status;
    }
    return null;
  }
}

/// Statut d'une inscription dans le schéma SQL `public.registrations`.
enum RegistrationStatus {
  proposee('proposee', 'En attente de la réponse'),
  acceptee('acceptee', 'Acceptée par le proche'),
  refusee('refusee', 'Refusée par le proche');

  const RegistrationStatus(this.sqlValue, this.label);

  final String sqlValue;
  final String label;

  static RegistrationStatus fromName(String? value) =>
      RegistrationStatus.values.firstWhere(
        (s) => s.sqlValue == value,
        orElse: () => RegistrationStatus.proposee,
      );
}

/// Détail d'une inscription d'une personne aidée à une activité.
class RegistrationRecord {
  const RegistrationRecord({
    required this.id,
    required this.activityId,
    required this.activityTitle,
    required this.activityStartsAt,
    required this.activityEndsAt,
    required this.activityLocation,
    required this.activityPhotos,
    required this.careRecipientId,
    required this.careRecipientName,
    this.careRecipientPhotoUrl,
    this.registeredBy,
    required this.status,
    required this.createdAt,
    this.taskId,
    this.attendance,
    this.attendanceNote,
  });

  final String id;
  final String activityId;
  final String activityTitle;
  final DateTime activityStartsAt;
  final DateTime activityEndsAt;
  final String activityLocation;
  final List<String> activityPhotos;
  final String careRecipientId;
  final String careRecipientName;
  final String? careRecipientPhotoUrl;
  /// La colonne est nulle quand le compte qui a proposé l'inscription a été supprimé (#83).
  final String? registeredBy;
  final String? taskId;
  final RegistrationStatus status;
  final AttendanceStatus? attendance;
  final String? attendanceNote;
  final DateTime createdAt;

  RegistrationRecord copyWith({
    String? taskId,
    RegistrationStatus? status,
    AttendanceStatus? attendance,
    String? attendanceNote,
    bool clearAttendanceNote = false,
  }) {
    return RegistrationRecord(
      id: id,
      activityId: activityId,
      activityTitle: activityTitle,
      activityStartsAt: activityStartsAt,
      activityEndsAt: activityEndsAt,
      activityLocation: activityLocation,
      activityPhotos: activityPhotos,
      careRecipientId: careRecipientId,
      careRecipientName: careRecipientName,
      careRecipientPhotoUrl: careRecipientPhotoUrl,
      registeredBy: registeredBy,
      taskId: taskId ?? this.taskId,
      status: status ?? this.status,
      attendance: attendance ?? this.attendance,
      attendanceNote:
          clearAttendanceNote ? null : (attendanceNote ?? this.attendanceNote),
      createdAt: createdAt,
    );
  }
}
