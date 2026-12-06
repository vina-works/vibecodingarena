/// Ouvre une adresse dans le navigateur de l'appareil, hors de l'app. Le paiement ne se fait
/// jamais dans l'app (règles d'Apple et de Google) : Stripe Checkout s'ouvre dans le navigateur.
abstract interface class UrlOpener {
  /// Vrai si le navigateur s'est ouvert.
  Future<bool> open(Uri url);
}
