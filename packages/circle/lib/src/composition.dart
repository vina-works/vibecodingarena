import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'presentation/circle_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// L'app ne voit que cette classe : sa signature ne change pas sans accord de l'orchestrateur.
class CircleFeature {
  CircleFeature(this.client);

  final SupabaseClient client;

  Widget page({required ValueChanged<String?> onCareRecipientSelected}) => CirclePage(onCareRecipientSelected: onCareRecipientSelected);
}
