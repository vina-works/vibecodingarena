# Écrans

Ce que chaque app montre, écran par écran. Une section par app.

## App Aîné (`apps/aine`)

### Accueil et abonnement

L'accueil vérifie l'abonnement de la personne aidée liée au compte (voir « Abonnement » et « Accès actif » dans le glossaire). Le texte se dit à « vous ».

| État de l'abonnement | Ce que voit la personne aidée |
|---|---|
| Fiche pas encore liée, ou fiche en erreur | Le message habituel, sans lecture de l'abonnement |
| Essai en cours ou abonnement actif | L'accueil complet : salutation, proposition, récap, nouvelles, Carnet du mois, lecture de document |
| Essai fini, abonnement résilié ou impayé | L'écran d'abonnement du package `vca_subscription`, en variante Aîné, à la place de l'accueil |
| Lecture de l'abonnement en erreur | L'accueil complet : ses écrans disent leurs propres erreurs |

Sur l'écran d'abonnement :

- Le message dit à la personne de ne rien faire et que la personne de sa famille qui s'occupe d'elle doit s'abonner (ou régler l'abonnement s'il existe encore).
- Aucun prix, aucun bouton ni lien d'achat. La personne aidée ne paie jamais.
- Le bouton d'appel de l'aidant (SOS) reste en bas, fixe, dans tous les cas. « Se déconnecter » reste aussi accessible.
- « Vérifier à nouveau » relit l'abonnement. Si la lecture échoue, une phrase le dit.
- L'abonnement est aussi relu au retour dans l'app : l'accueil revient dès que la famille a payé, et l'écran d'abonnement apparaît si l'accès s'arrête pendant que l'app est ouverte.
- Boutons de 84 px et texte de 26 px comme sur l'accueil. Au-delà de 160 % de taille de texte, tout défile ensemble.
- Ce contrôle est un choix d'affichage. La base refuse déjà les données d'une personne aidée sans accès actif (RLS, #260).
