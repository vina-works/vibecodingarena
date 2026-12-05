import 'package:vca_shared/vca_shared.dart';

class Profile {
  const Profile({
    required this.id,
    required this.email,
    required this.role,
    this.displayName,
  });

  final String id;
  final String email;
  final String? displayName;
  final AppRole role;
}
