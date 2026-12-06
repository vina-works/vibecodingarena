import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_ocr/vca_ocr.dart';

void main() {
  test('OcrController se câble via Supabase sans clé API statique', () {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'cle-publishable-de-test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final controller = OcrController(
      composeOcr(
        baseUrl: 'https://api.sunshyne.cc',
        supabaseClient: client,
      ),
    );
    expect(controller.busy, isFalse);
  });
}
