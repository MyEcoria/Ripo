# Contribuer à Ripo

## Branches

| Branche | Rôle |
| --- | --- |
| `dev` | Branche de travail : tous les commits arrivent ici. |
| `main` | Version publiée : on n'y commite jamais directement, elle ne reçoit que des pull requests depuis `dev`. |

Le flux :

1. Partir de `dev` à jour : `git switch dev && git pull`.
2. Commiter sur `dev` (ou sur une branche courte tirée de `dev`, fusionnée ensuite dans `dev`), puis pousser.
3. Quand `dev` est prête à sortir, ouvrir une pull request `dev → main`.
4. La CI doit être verte avant de fusionner.
5. Chaque fusion dans `main` publie automatiquement une release de l'app élève (voir plus bas).

## Messages de commit

[Conventional Commits](https://www.conventionalcommits.org/fr/), en français :

```
feat(mobile): …     nouvelle fonctionnalité
fix(backend): …     correction
docs: …             documentation
test: …             tests
refactor: …         réorganisation sans changement de comportement
chore: …            outillage, dépendances, CI
```

Portées utilisées : `backend`, `frontend` (site professeur), `mobile` (app élève), `ci`.

## Vérifier avant de pousser

```bash
cd backend && cargo test
cd frontend && npm run build
cd mobile && flutter analyze && flutter test
```

Le code neuf arrive avec ses tests. Ne jamais commiter de secret (`.env`, `key.properties`, `*.jks`).

## Intégration continue

| Workflow | Quand | Ce qu'il fait |
| --- | --- | --- |
| `CI` (`.github/workflows/ci.yml`) | push sur `dev`, pull request vers `main` ou `dev` | `cargo test`, build du site, `flutter analyze` et `flutter test` |
| `Release APK` (`.github/workflows/release.yml`) | chaque commit ou merge sur `main` (ou à la main) | tests de l'app, APK de production, release GitHub `vX.Y.Z` avec l'APK joint |

### Versions

Les releases sont nommées `vX.Y.Z` :

- `X.Y` vient de `version:` dans `mobile/pubspec.yaml`. On le change à la main pour une évolution notable.
- `Z` est le numéro d'exécution du workflow, il augmente tout seul à chaque release.

### Réglages du dépôt GitHub

Ces réglages sont optionnels : sans eux, la release fonctionne quand même.

| Réglage | Type | Rôle |
| --- | --- | --- |
| `RIPO_API_URL` | variable | Adresse de l'API compilée dans l'APK, par exemple `https://ripo.exemple.fr/api`. Sans elle, l'élève saisit l'adresse avec le lien « Serveur » de l'écran de connexion. |
| `ANDROID_KEYSTORE_BASE64` | secret | Clé de signature (`base64 -w0 release.jks`). Sans elle, l'APK est signé avec la clé de debug : il s'installe, mais ne pourra pas être mis à jour par une version signée avec une vraie clé. |
| `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | secrets | Mots de passe et alias de cette clé. |

L'APK de production n'accepte que des adresses HTTPS. Pour une démo sur un réseau local en HTTP, utiliser un APK de debug (`flutter build apk --debug`).
