/// Type d'une structure partenaire dans le schéma SQL `public.organizations`.
enum OrganizationType {
  association('association', 'Association'),
  ccas('ccas', 'CCAS'),
  ehpad('ehpad', 'EHPAD'),
  mairie('mairie', 'Mairie');

  const OrganizationType(this.sqlValue, this.label);

  final String sqlValue;
  final String label;

  static OrganizationType fromName(String? value) =>
      OrganizationType.values.firstWhere(
        (t) => t.sqlValue == value,
        orElse: () => OrganizationType.association,
      );
}

/// Structure partenaire (association, CCAS, EHPAD ou mairie).
class Organization {
  const Organization({
    required this.id,
    required this.name,
    required this.type,
    required this.address,
    required this.createdAt,
  });

  final String id;
  final String name;
  final OrganizationType type;
  final String address;
  final DateTime createdAt;
}
