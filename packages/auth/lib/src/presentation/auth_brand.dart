import 'package:flutter/widgets.dart';

/// Nom et logo de l'app, affichés au-dessus des champs de connexion et
/// d'inscription. Chaque app fournit les siens : la feature auth ne porte
/// aucune image.
class AuthBrand {
  const AuthBrand({required this.name, required this.logo});

  /// Nom de l'app, tel qu'il se lit à l'écran.
  final String name;

  /// Logo de l'app. Il est décoratif : le nom le dit déjà aux lecteurs d'écran.
  final Widget logo;
}
