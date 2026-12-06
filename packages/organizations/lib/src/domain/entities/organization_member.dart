/// Membre du personnel rattaché à une structure partenaire (`organization_staff`).
class OrganizationMember {
  const OrganizationMember({
    required this.profileId,
    required this.email,
    required this.createdAt,
    this.displayName,
    this.photoPath,
    this.photoUrl,
  });

  final String profileId;
  final String? displayName;
  final String email;
  final String? photoPath;
  final String? photoUrl;
  final DateTime createdAt;

  String get label =>
      (displayName != null && displayName!.trim().isNotEmpty)
          ? displayName!.trim()
          : email;
}
