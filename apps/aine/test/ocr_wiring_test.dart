import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_ocr/vca_ocr.dart';

void main() {
  test('composeOcr se câble avec un client Supabase sans clé API statique', () {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'cle-publishable-de-test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final useCases = composeOcr(
      baseUrl: 'https://api.sunshyne.cc',
      supabaseClient: client,
    );
    expect(useCases.extractText, isNotNull);
  });
}
