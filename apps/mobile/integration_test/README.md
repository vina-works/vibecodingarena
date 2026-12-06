# Suite e2e de l'app mobile

Ces tests pilotent la vraie app dans Chrome, branchée sur la pile Supabase distante (`https://famille.tenkko.fr`). Ils se connectent avec des comptes de test et lisent ou écrivent de vraies données.

Un fichier par feature : `integration_test/<feature>_test.dart`, chacun avec son `main()`. Le dossier `support/` regroupe le démarrage de l'app (`boot.dart`), la configuration (`e2e_config.dart`) et la connexion (`session.dart`).

## Exception aux règles de test

`AGENTS.md` veut des tests qui ne touchent jamais le réseau. Cette suite le touche, c'est son but : elle vérifie l'app contre le vrai backend. Elle reste donc à part :

- hors de `dart run tool/check.dart`, qui ne lance que `test/` et `acceptance/` ;
- hors de la CI, qui n'a ni les comptes de test ni Chrome.

Elle se lance à la main, avant une recette ou après un changement qui touche plusieurs features. `flutter analyze` (et donc `tool/check.dart`) vérifie quand même que son code compile.

## Prérequis

- Flutter, et `flutter pub get` lancé à la racine du dépôt.
- Google Chrome.
- chromedriver, de la même version majeure que Chrome. Pour connaître la version de Chrome, ouvre `chrome://version`. Puis, dans un dossier hors du dépôt :

  ```bash
  npx @puppeteer/browsers install chromedriver@<version de Chrome>
  ```

  La commande affiche le chemin de `chromedriver`. Lance-le sur le port 4444 et laisse-le tourner :

  ```bash
  chromedriver --port=4444
  ```

## Configuration

Copie `config/e2e.example.json` en `config/e2e.json`, à la racine du dépôt, et remplace chaque valeur. Ce fichier est ignoré par git : il ne quitte jamais ta machine.

Chaque clé est lue à la demande. Un fichier de test n'exige que les clés qu'il utilise ; s'il en manque une, le test échoue avec une phrase qui la nomme.

## Données de test sur la pile distante

Les comptes, les proches, la structure, les activités et le journal de test sont décrits sur la page Notion « Recette Vibe Coding Arena, app mobile, 6 décembre 2026 ». Les identifiants n'y sont pas recopiés ici : demande-les à Terence.

En résumé :

- compte A, aidant principal, et compte B, simple membre ;
- proche P (ville et centres d'intérêt renseignés) et proche V (rien de renseigné), dont A est l'aidant principal ;
- une structure de test avec une activité à venir et deux activités passées, avec et sans photo ;
- un EHPAD de test avec une entrée de journal sur P.

Toute donnée créée par un test commence par `e2e-` et se supprime à la fin du test. Un test qui modifie la ville ou les centres d'intérêt d'un proche les remet comme avant.

## Lancer un fichier

Chromedriver doit tourner sur le port 4444. Depuis `apps/mobile` :

```bash
flutter drive -d web-server --browser-name=chrome --browser-dimension=375,812 \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/smoke_test.dart \
  --dart-define-from-file=../../config/e2e.json
```

Remplace `smoke_test.dart` par le fichier voulu. La largeur de 375 px est celle d'un petit téléphone : un débordement y fait échouer le test.

## Recette manuelle

Ces parcours restent hors de la suite, parce qu'ils laissent des traces qu'on ne peut pas effacer ou qu'ils passent par un e-mail. Ils se vérifient à la main, à chaque recette :

- inscription d'un nouveau compte, avec l'e-mail de confirmation ;
- mot de passe oublié : envoi du lien, ouverture du lien, choix d'un nouveau mot de passe ;
- création d'un cercle pour un nouveau proche (le proche ne se supprime plus ensuite) ;
- création d'un compte Aîné et première connexion de ce compte ;
- invitation d'un membre et réception de l'e-mail d'invitation ;
- dictée avec un vrai micro (la suite la simule).

Les sélecteurs de date et d'heure s'affichent en anglais (« OK », « Cancel ») : l'app n'a pas encore de traduction française. C'est un constat de recette, à suivre sur une issue.
