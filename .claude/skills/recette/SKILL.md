---
name: recette
description: Dérouler la recette d'un écran ou d'un lot avant de le déclarer terminé (formulaires, messages, accessibilité, droits). À utiliser avant d'ouvrir une PR qui touche l'interface.
---

# Recette

Lancer la base locale et l'app (commandes dans `README.md`), puis pour chaque écran touché, dans le navigateur :

- **Formulaires** : après une erreur de validation, les champs saisis sont conservés (sauf les mots de passe) ; le message d'erreur dit quoi corriger ; le bouton est désactivé pendant l'envoi.
- **Confirmations** : toute action qui réussit affiche un message (« Mot de passe mis à jour », « Enregistré »), jamais un silence.
- **Droits** : un utilisateur sans la permission ne voit pas l'action, et la base la refuse quand on l'appelle directement par l'API (RLS).
- **États** : chargement, vide, erreur. Un écran sans donnée explique quoi faire.
- **Accessibilité** : chaque champ a un `labelText`, les messages d'erreur sont dans un `Semantics(liveRegion: true)`, le focus est visible, tout se fait au clavier (Tab, Entrée).
- **Mobile** : largeur 375 px, pas de bande jaune et noire d'overflow, pas de défilement horizontal.
- **Texte** : français, tutoiement (vouvoiement pour un texte que lit un aîné), sans emoji ni tiret cadratin.
- **E-mails** : ouvrir Mailpit (http://127.0.0.1:54424), vérifier l'objet, le texte et que le lien ramène sur l'app.
- **Base** : `npx supabase db reset` puis le parcours complet, pour s'assurer que le schéma est cohérent.

Noter dans la PR ce qui a été vérifié et ce qui ne l'a pas été.
