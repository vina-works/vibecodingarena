import 'package:vca_shared/vca_shared.dart';

import '../entities/subscription.dart';

/// Contrat de l'abonnement d'une personne aidée. L'écriture n'existe pas ici : seul le
/// serveur écrit l'abonnement (webhook Stripe), le front ne fait que lire et lancer un paiement.
abstract interface class SubscriptionRepository {
  /// L'abonnement de la personne aidée, ou une erreur `notFound` si la base n'en a aucun.
  Future<Result<Subscription>> subscriptionOf(String careRecipientId);

  /// L'adresse de la page Stripe Checkout où l'aidant principal s'abonne.
  Future<Result<Uri>> checkoutUrl(String careRecipientId);

  /// L'adresse du portail Stripe où l'aidant principal gère ou résilie son abonnement.
  Future<Result<Uri>> billingPortalUrl(String careRecipientId);
}
