import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_mobile/main.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/vca_tasks.dart';

void main() {
  test("familyFeatures câble la lecture et l'écriture du téléphone dans CircleFeature", () async {
    final client = SupabaseClient('https://example.supabase.co', 'cle-de-test');
    final features = familyFeatures(client, TasksFeature(client));

    expect(features.circle.readMyPhone, isNotNull);
    expect(features.circle.saveMyPhone, isNotNull);

    final res = await features.circle.saveMyPhone!('06 12 34 56 78');
    expect(res, isA<Err<String?>>());
    final err = (res as Err<String?>).error;
    expect(err.code, AppErrorCode.unauthenticated);
    expect(err.message, 'Ta session a expiré. Reconnecte-toi.');
  });
}
