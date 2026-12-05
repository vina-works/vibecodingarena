import 'package:vca_circle/src/domain/repositories/elder_account_repository.dart';
import 'package:vca_shared/vca_shared.dart';

/// Faux repository qui respecte le contrat de `create-elder-account`, sans réseau.
class FakeElderAccountRepository implements ElderAccountRepository {
  AppError? error;
  int calls = 0;
  (String careRecipientId, String email, String password)? last;

  @override
  Future<Result<String>> createElderAccount(
      {required String careRecipientId, required String email, required String password}) async {
    calls++;
    last = (careRecipientId, email, password);
    return error == null ? const Result.ok('compte-1') : Result.err(error!);
  }
}
