# Scénarios d'acceptation

Ces tests décrivent ce que l'utilisateur doit pouvoir faire, du point de vue de l'écran. Ils sont écrits et validés par un humain.

- Une PR de ticket ne modifie jamais ce dossier. `CODEOWNERS` exige l'avis du propriétaire pour toute modification, et un check de la CI échoue si une PR de ticket y touche.
- Si un scénario doit changer, c'est une décision produit : passer le ticket en Need human.
- Chaque app a son dossier `acceptance/` (`apps/<app>/acceptance/`). Lancer : `cd apps/<app> && flutter test acceptance`, ou `dart run tool/check.dart` depuis la racine.
- Chaque scénario porte le nom d'un comportement observable, pas d'une fonction. Il n'utilise que l'interface (champs, boutons, textes visibles).
