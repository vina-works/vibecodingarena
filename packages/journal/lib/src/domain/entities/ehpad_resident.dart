/// Résident rattaché à un EHPAD partenaire (`care_recipients.ehpad_id`).
class EhpadResident {
  const EhpadResident({
    required this.id,
    required this.fullName,
    this.photoPath,
    this.photoUrl,
  });

  final String id;
  final String fullName;
  final String? photoPath;
  final String? photoUrl;
}
