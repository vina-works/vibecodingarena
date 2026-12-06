import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_recap_repository.dart';
import 'domain/usecases/generate_monthly_recap.dart';
import 'domain/usecases/get_recap_download_url.dart';
import 'domain/usecases/list_ehpad_recap_residents.dart';
import 'domain/usecases/list_monthly_recaps.dart';

/// Ensemble des use cases du Carnet du mois injectés dans le contrôleur.
class RecapUseCases {
  const RecapUseCases({
    required this.listEhpadResidents,
    required this.listMonthlyRecaps,
    required this.getRecapDownloadUrl,
    required this.generateMonthlyRecap,
  });

  final ListEhpadRecapResidents listEhpadResidents;
  final ListMonthlyRecaps listMonthlyRecaps;
  final GetRecapDownloadUrl getRecapDownloadUrl;
  final GenerateMonthlyRecap generateMonthlyRecap;
}

/// Câblage Supabase de la feature `vca_recap`.
RecapUseCases composeRecap(SupabaseClient client) {
  final repository = SupabaseRecapRepository(client);
  return RecapUseCases(
    listEhpadResidents: makeListEhpadRecapResidents(repository: repository),
    listMonthlyRecaps: makeListMonthlyRecaps(repository: repository),
    getRecapDownloadUrl: makeGetRecapDownloadUrl(repository: repository),
    generateMonthlyRecap: makeGenerateMonthlyRecap(repository: repository),
  );
}
