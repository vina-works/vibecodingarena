---
description: Commit les changements avec un message conforme (type(scope): description, 72 car. max)
allowed-tools: Bash(git status:*), Bash(git diff:*), Bash(git add:*), Bash(git commit:*), Bash(git log:*)
---

Regarde `git status` et `git diff`, puis crée un commit.

Règles :
- Format `type(scope): description`, types : feat, fix, docs, style, refactor, perf, test, build, ci, chore, revert. Scope facultatif (`auth`, `docker`, `db`...).
- Première ligne de 72 caractères maximum. Corps libre si le pourquoi n'est pas évident.
- Si un numéro d'issue figure dans $ARGUMENTS ou dans le nom de la branche, l'ajouter après le deux-points (`feat(auth): #42 ajoute ...`). Ne jamais en inventer un.
- Lance `flutter analyze && flutter test` avant de committer. Ne committe pas si ça échoue.
- Ne committe jamais un fichier `.env*` (sauf `.env.example`) ni une clé secrète.
- Ne contourne jamais un hook avec `--no-verify`.
