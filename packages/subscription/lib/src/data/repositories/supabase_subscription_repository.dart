import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vca_shared/vca_shared.dart';

import '../../domain/entities/subscription.dart';
import '../../domain/repositories/subscription_repository.dart';

/// Les seules colonnes lisibles par l'API (voir `grant select` de la migration). Les
/// identifiants Stripe n'y sont pas : les demander ferait refuser toute la requête.
const _columns = 'care_recipient_id, status, trial_ends_at, current_period_end';

const _readFailed = AppError(AppErrorCode.unexpected, "L'abonnement n'a pas pu être lu. Réessaie.");
const _notFound = AppError(AppErrorCode.notFound, "Aucun abonnement n'existe pour cette personne.");
const _pageFailed = AppError(AppErrorCode.unexpected, "La page de paiement n'a pas pu s'ouvrir. Réessaie plus tard.");

/// Phrase par défaut de chaque code du contrat des fonctions, quand elles n'en donnent pas.
const _defaults = {
  400: AppError(AppErrorCode.validation, "La demande n'est pas valide. Réessaie."),
  401: AppError(AppErrorCode.unauthenticated, 'Ta session a expiré. Reconnecte-toi.'),
  403: AppError(AppErrorCode.forbidden, "Seul l'aidant principal peut gérer l'abonnement."),
  404: AppError(AppErrorCode.notFound, "Cette personne aidée n'existe pas."),
  409: AppError(AppErrorCode.conflict, "L'abonnement a déjà été pris. Recharge l'écran."),
};

/// Lit `subscriptions` (RLS : le cercle et le compte Aîné lié) et demande à deux Edge Functions
/// l'adresse des pages Stripe. Le front n'écrit jamais l'abonnement : seul le webhook l'écrit.
class SupabaseSubscriptionRepository implements SubscriptionRepository {
  SupabaseSubscriptionRepository(
    this._client, {
    this.checkoutFunction = 'create-checkout-session',
    this.portalFunction = 'create-billing-portal',
  });

  final SupabaseClient _client;

  /// Les noms des Edge Functions (#258). Passés au constructeur : ce package ne dépend pas de leur code.
  final String checkoutFunction;
  final String portalFunction;

  @override
  Future<Result<Subscription>> subscriptionOf(String careRecipientId) async {
    try {
      final row = await _client
          .from('subscriptions')
          .select(_columns)
          .eq('care_recipient_id', careRecipientId)
          .maybeSingle();
      return row == null ? const Result.err(_notFound) : Result.ok(subscriptionFromRow(row));
    } catch (_) {
      return const Result.err(_readFailed);
    }
  }

  @override
  Future<Result<Uri>> checkoutUrl(String careRecipientId) => _hostedPage(checkoutFunction, careRecipientId);

  @override
  Future<Result<Uri>> billingPortalUrl(String careRecipientId) => _hostedPage(portalFunction, careRecipientId);

  Future<Result<Uri>> _hostedPage(String function, String careRecipientId) async {
    try {
      final response = await _client.functions.invoke(function, body: {'care_recipient_id': careRecipientId});
      return hostedPageResult(status: response.status, body: response.data);
    } on FunctionException catch (e) {
      // Le relais de Supabase répond aussi par une FunctionException, au message technique
      // parfois en anglais : seule la fonction parle à l'utilisateur.
      return hostedPageResult(status: e.status, body: e.details);
    } catch (_) {
      return const Result.err(_pageFailed);
    }
  }
}

Subscription subscriptionFromRow(Map<String, dynamic> row) => Subscription(
  careRecipientId: row['care_recipient_id'] as String,
  status: row['status'] as String?,
  trialEndsAt: _date(row['trial_ends_at']),
  currentPeriodEnd: _date(row['current_period_end']),
);

DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value)?.toUtc() : null;

/// Lit la réponse d'une fonction Stripe : `200 { url }`, ou une erreur avec `{ error }`.
/// La phrase de la fonction n'est montrée que pour les codes du contrat (4xx) : une erreur
/// 5xx peut porter une trace. Un 404 sans phrase vient du relais Supabase (fonction non
/// déployée), pas de la fonction : dire « personne aidée introuvable » serait faux.
Result<Uri> hostedPageResult({required int status, Object? body}) {
  if (status >= 200 && status < 300) {
    final url = body is Map ? body['url'] : null;
    final uri = url is String && url.isNotEmpty ? Uri.tryParse(url) : null;
    return uri == null ? const Result.err(_pageFailed) : Result.ok(uri);
  }
  final fallback = _defaults[status];
  if (fallback == null) return const Result.err(_pageFailed);
  final message = body is Map ? body['error'] : null;
  final hasMessage = message is String && message.trim().isNotEmpty;
  if (status == 404 && !hasMessage) return const Result.err(_pageFailed);
  return Result.err(hasMessage ? AppError(fallback.code, message.trim()) : fallback);
}
