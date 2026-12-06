import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/repositories/supabase_subscription_repository.dart';
import 'data/url_launcher_opener.dart';
import 'domain/entities/subscription.dart';
import 'domain/url_opener.dart';
import 'domain/usecases/get_subscription.dart';
import 'domain/usecases/open_billing_portal.dart';
import 'domain/usecases/start_checkout.dart';
import 'presentation/paywall_page.dart';

/// Point d'entrée de la feature, seul fichier qui connaît use cases ET data.
/// [opener] ouvre le navigateur : une app ou un test peut en injecter un autre.
class SubscriptionFeature {
  SubscriptionFeature._(this.getSubscription, this.startCheckout, this.openBillingPortal);

  factory SubscriptionFeature(
    SupabaseClient client, {
    UrlOpener opener = const UrlLauncherOpener(),
    String checkoutFunction = 'create-checkout-session',
    String portalFunction = 'create-billing-portal',
  }) {
    final repository = SupabaseSubscriptionRepository(
      client,
      checkoutFunction: checkoutFunction,
      portalFunction: portalFunction,
    );
    return SubscriptionFeature._(
      makeGetSubscription(repository: repository),
      makeStartCheckout(repository: repository, opener: opener),
      makeOpenBillingPortal(repository: repository, opener: opener),
    );
  }

  final GetSubscription getSubscription;
  final StartCheckout startCheckout;
  final OpenBillingPortal openBillingPortal;

  /// L'écran de l'abonnement de la personne aidée, avec le texte de [audience].
  /// [onSubscriptionRead] reçoit l'état de chaque lecture réussie de l'écran (chargement,
  /// « Actualiser », « Réessayer ») : l'app s'en sert pour rouvrir ses écrans dès que l'accès est actif.
  Widget paywallPage({
    required String careRecipientId,
    required PaywallAudience audience,
    String? careRecipientName,
    ValueChanged<SubscriptionState>? onSubscriptionRead,
  }) =>
      PaywallPage(
        careRecipientId: careRecipientId,
        audience: audience,
        careRecipientName: careRecipientName,
        onSubscriptionRead: onSubscriptionRead,
        getSubscription: getSubscription,
        startCheckout: startCheckout,
        openBillingPortal: openBillingPortal,
      );
}
