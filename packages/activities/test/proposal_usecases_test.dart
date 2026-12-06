import 'package:flutter_test/flutter_test.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_shared/vca_shared.dart';

class _FakeProposalRepository implements ProposalRepository {
  Result<ActivityProposal?> pendingResult = const Result.ok(null);
  Result<ActivityProposal>? answerResult;
  String? lastCareRecipientId;
  String? lastRegistrationId;
  bool? lastAccepted;
  int pendingCalls = 0;
  int answerCalls = 0;

  @override
  Future<Result<ActivityProposal?>> pendingProposal({
    required String careRecipientId,
  }) async {
    pendingCalls++;
    lastCareRecipientId = careRecipientId;
    return pendingResult;
  }

  @override
  Future<Result<ActivityProposal>> answerProposal({
    required String registrationId,
    required bool accepted,
  }) async {
    answerCalls++;
    lastRegistrationId = registrationId;
    lastAccepted = accepted;
    return answerResult ??
        Result.ok(
          ActivityProposal(
            registrationId: registrationId,
            activityTitle: 'Chant',
            startsAt: DateTime.utc(2026, 12, 10, 14),
            endsAt: DateTime.utc(2026, 12, 10, 16),
            location: 'Salle des fêtes',
            status: accepted
                ? RegistrationStatus.acceptee
                : RegistrationStatus.refusee,
          ),
        );
  }
}

void main() {
  group('LoadProposal', () {
    test('refuse un id vide ou blanc sans appeler le repository', () async {
      final repo = _FakeProposalRepository();
      final loadProposal = makeLoadProposal(repository: repo);

      final resEmpty = await loadProposal(careRecipientId: '');
      expect(resEmpty.isOk, isFalse);
      expect(
        resEmpty.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation,
      );
      expect(
        resEmpty.when(ok: (_) => null, err: (e) => e.message),
        "Votre compte n'est pas encore relié à votre fiche.",
      );
      expect(repo.pendingCalls, 0);

      final resSpaces = await loadProposal(careRecipientId: '   ');
      expect(resSpaces.isOk, isFalse);
      expect(repo.pendingCalls, 0);
    });

    test('transmet un id rogné au repository', () async {
      final repo = _FakeProposalRepository();
      final loadProposal = makeLoadProposal(repository: repo);

      final res = await loadProposal(careRecipientId: '  cr-42  ');
      expect(res.isOk, isTrue);
      expect(repo.pendingCalls, 1);
      expect(repo.lastCareRecipientId, 'cr-42');
    });

    test('propage l\'erreur du repository telle quelle', () async {
      final repo = _FakeProposalRepository()
        ..pendingResult = const Result.err(
          AppError(AppErrorCode.unexpected, 'Erreur de base.'),
        );
      final loadProposal = makeLoadProposal(repository: repo);

      final res = await loadProposal(careRecipientId: 'cr-1');
      expect(
        res.when(ok: (_) => null, err: (e) => e.message),
        'Erreur de base.',
      );
    });
  });

  group('AnswerProposal', () {
    test('refuse un id vide ou blanc sans appeler le repository', () async {
      final repo = _FakeProposalRepository();
      final answerProposal = makeAnswerProposal(repository: repo);

      final res = await answerProposal(registrationId: '', accepted: true);
      expect(res.isOk, isFalse);
      expect(
        res.when(ok: (_) => null, err: (e) => e.code),
        AppErrorCode.validation,
      );
      expect(
        res.when(ok: (_) => null, err: (e) => e.message),
        "Cette proposition n'existe plus.",
      );
      expect(repo.answerCalls, 0);

      final resSpaces = await answerProposal(
        registrationId: '   ',
        accepted: false,
      );
      expect(resSpaces.isOk, isFalse);
      expect(repo.answerCalls, 0);
    });

    test('transmet l\'id rogné et le booléen accepted tel quel', () async {
      final repo = _FakeProposalRepository();
      final answerProposal = makeAnswerProposal(repository: repo);

      final resTrue = await answerProposal(
        registrationId: '  reg-1  ',
        accepted: true,
      );
      expect(resTrue.isOk, isTrue);
      expect(repo.answerCalls, 1);
      expect(repo.lastRegistrationId, 'reg-1');
      expect(repo.lastAccepted, isTrue);

      final resFalse = await answerProposal(
        registrationId: 'reg-2',
        accepted: false,
      );
      expect(resFalse.isOk, isTrue);
      expect(repo.answerCalls, 2);
      expect(repo.lastRegistrationId, 'reg-2');
      expect(repo.lastAccepted, isFalse);
    });

    test('propage l\'erreur du repository telle quelle', () async {
      final repo = _FakeProposalRepository()
        ..answerResult = const Result.err(
          AppError(AppErrorCode.forbidden, 'Non permis.'),
        );
      final answerProposal = makeAnswerProposal(repository: repo);

      final res = await answerProposal(registrationId: 'reg-1', accepted: true);
      expect(res.when(ok: (_) => null, err: (e) => e.message), 'Non permis.');
    });
  });
}
