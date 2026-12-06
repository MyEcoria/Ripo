# Ripo · Défi puis réplique

Application anti-IA pour les devoirs maison. Le professeur donne un devoir, l'élève photographie sa copie page par page, le texte est extrait, puis l'élève doit prouver qu'il l'a écrite en jouant à deux jeux chronométrés :

- **Le duel** : deux manches (un défi, puis une contre-attaque) avec des questions sur sa propre copie, à l'écrit ou à l'oral.
- **Qui a écrit ça ?** : le serveur tire jusqu'à 6 phrases de la copie, dont la moitié est reformulée par Claude (même forme, autres mots, un détail changé). L'élève a 10 secondes par phrase pour dire si c'est la sienne ; 15 XP par bonne réponse, +10 XP s'il a tout bon. Une seule partie par copie.

Le professeur voit, par devoir, qui a rendu sa copie, qui a joué, où la classe bloque, et un indice de confiance par élève (un signal, pas une preuve de triche).

## Architecture

```
backend/    API Rust (axum), données en mémoire sauvegardées dans data.json
frontend/   Site web du professeur : React + Vite + TypeScript, d'après la maquette « Défi puis réplique »
mobile/     App Flutter des élèves (Android, iOS) : photos de la copie, duel, « Qui a écrit ça ? », coffre
```

Les élèves n'utilisent que l'app mobile : un compte élève qui se connecte au site est renvoyé vers l'app, et l'app refuse les comptes professeur.

## Lancer avec Docker

```bash
cp backend/.env.example backend/.env   # optionnel : clé API et modèles
docker compose up --build
```

L'app est sur http://localhost:3000 (changer avec `WEB_PORT`). Deux conteneurs : `backend` (Rust, données dans le volume `ripo-data`) et `frontend` (nginx sans privilèges, qui sert React et relaie `/api` vers le backend). Les deux tournent sans droits root, sans capacités Linux et avec une sonde de santé. `WEB_BIND=127.0.0.1` limite le site à la machine (derrière un proxy HTTPS par exemple).

> Volume créé par une ancienne version (backend en root) : `docker compose run --rm --user root --entrypoint chown backend -R ripo:ripo /data`, ou supprimer le volume si les données ne comptent pas.

## Lancer en local

```bash
# 1. Backend (port 8080)
cd backend
cp .env.example .env   # puis renseigner ANTHROPIC_API_KEY et les modèles (optionnel)
cargo run

# 2. Frontend (port 5173, relaie /api vers le backend)
cd frontend
npm install
npm run dev
```

```bash
# 3. App élève (Flutter 3.50+)
cd mobile
flutter pub get
flutter run                                   # émulateur Android : l'API est attendue sur http://10.0.2.2:3000/api
flutter run --dart-define=RIPO_API=http://192.168.1.20:3000/api   # téléphone sur le même Wi-Fi
flutter build apk --debug                     # APK de démo : build/app/outputs/flutter-apk/app-debug.apk
flutter test                                  # tests de l'app
```

Sur l'écran de connexion de l'app, le lien « Serveur » permet aussi de changer l'adresse de l'API. Le HTTP en clair n'est autorisé que dans les builds de debug (démo sur le réseau local) ; une version de production doit viser une adresse HTTPS (`--dart-define=RIPO_API=https://…`) et être signée avec une vraie clé.

Comptes de démonstration, créés au premier démarrage seulement si `SEED_DEMO=1` (mot de passe `demo1234`) : `eleve@ripo.app` et `prof@ripo.app`. Ne pas activer en production.

### Variables d'environnement du backend

| Variable | Rôle | Défaut |
| --- | --- | --- |
| `ANTHROPIC_API_KEY` | Active la lecture des photos (OCR), des questions du duel et des reformulations de « Qui a écrit ça ? » générées par Claude | absente |
| `ANTHROPIC_MODEL` | Modèle par défaut | `claude-sonnet-5-5` |
| `ANTHROPIC_MODEL_OCR`, `_DUEL`, `_HUNT` | Modèle de la lecture des photos, du duel, de « Qui a écrit ça ? » (sinon `ANTHROPIC_MODEL`) | `ANTHROPIC_MODEL` |
| `PORT` | Port de l'API | `8080` |
| `RIPO_DATA` | Fichier de sauvegarde | `data.json` |
| `RIPO_CORS_ORIGINS` | Origines autorisées à appeler l'API depuis un navigateur, séparées par des virgules (inutile avec Docker : le site passe par nginx) | aucune |

Sans clé API : la lecture des photos est indisponible (l'élève peut saisir le texte à la main), et le duel et « Qui a écrit ça ? » utilisent des questions et des imitations (synonymes, propositions inversées) générées localement à partir de la copie.

## Capteurs du téléphone

Pendant le duel et « Qui a écrit ça ? », l'app vérifie avec les capteurs de mouvement (gyroscope, accéléromètre ; jamais la caméra) que le téléphone est tenu en main et levé face à l'élève, et compte le temps passé hors de l'app. Le calcul se fait sur le téléphone : seul un résumé par manche (deux proportions et un temps) est envoyé. Il baisse l'indice de confiance et prévient le professeur. Si l'élève quitte l'app pendant un jeu, même un instant, le jeu est annulé (`POST /api/assignments/{id}/duel/abandon` ou `/api/hunts/{id}/abandon`) : l'XP de la tentative est retiré et il doit le recommencer, avec de nouvelles questions ou phrases tirées au sort. Sur Android, les captures et enregistrements d'écran de l'app sont bloqués (iOS ne permet pas de les empêcher).

## Classes

Un élève entre dans une classe uniquement sur invitation : le professeur ajoute son adresse, l'élève voit l'invitation dans l'onglet Devoirs de l'app et l'accepte ou la refuse. Il n'est que dans **une classe par matière** : accepter une autre classe de la même matière le fait quitter l'ancienne (changement de classe). Il peut être en même temps dans des classes de matières différentes. Seul le professeur peut retirer un élève.

Rien n'est effacé : chaque passage garde ses dates (invité, arrivé, parti) et la classe d'où l'élève vient ou vers laquelle il part. Le professeur le voit dans la liste des élèves, et le travail d'un élève parti reste dans le suivi. Les jeux restent liés à l'élève et au devoir : changer de classe ne permet pas de les rejouer.

| Route | Qui | Rôle |
| --- | --- | --- |
| `POST /api/classes/{id}/invite` | professeur | invite des adresses (200 élèves au plus par classe) |
| `POST /api/classes/{id}/remove` | professeur | retire un élève ou annule son invitation |
| `GET /api/invitations` | élève | invitations en attente, avec la classe qu'il quitterait |
| `POST /api/classes/{id}/accept`, `/decline` | élève | accepte ou refuse |

## Emails

Le backend envoie deux emails en SMTP : un email de confirmation à la création d'un compte, et un email d'invitation quand un professeur ajoute une adresse à une classe (avec, si l'élève n'a pas encore de compte, le lien de téléchargement de l'app). Les réglages sont dans `backend/.env` (voir `backend/.env.example`) :

| Variable | Rôle |
| --- | --- |
| `SMTP_HOST` | serveur SMTP ; vide = aucun email, et les comptes sont actifs tout de suite |
| `SMTP_SECURITY` | `starttls` (défaut, port 587), `tls` (465) ou `none` (serveur de test local uniquement) |
| `SMTP_PORT` | port, si différent du défaut |
| `SMTP_USER`, `SMTP_PASSWORD` | identifiants, si le serveur en demande |
| `SMTP_FROM` | expéditeur, par exemple `Ripo <contact@exemple.fr>` ; le compte SMTP doit avoir le droit d'envoyer avec cette adresse |
| `RIPO_WEB_URL` | adresse publique du site (le front, sans `/api`), par exemple `https://ripo.exemple.fr` ; obligatoire avec `SMTP_HOST` |
| `RIPO_APP_URL` | lien de téléchargement de l'APK, mis dans les emails d'invitation |

Pour vérifier la configuration : `cd backend && cargo run -- --test-email ton.adresse@exemple.fr` (affiche l'erreur SMTP exacte en cas d'échec).

L'envoi se fait en tâche de fond : une panne du serveur mail ne bloque pas une invitation (l'erreur est écrite dans les logs du backend). Une même adresse ne reçoit pas plus d'un email d'invitation par classe et par 24 h, un professeur fait partir au plus 300 emails d'invitation par jour, et le serveur envoie au plus 200 emails de confirmation par heure.

### Confirmation de l'adresse

Avec les emails activés, un compte neuf reste inactif jusqu'à sa confirmation :

1. l'email contient un lien vers le site : `RIPO_WEB_URL/app/confirmer?token=…` pour un élève (la page ouvre l'app avec `ripo://app/confirmer?token=…` ; le lien `ripo://` est aussi dans l'email), `RIPO_WEB_URL/confirmer?token=…` pour un professeur ;
2. la page de confirmation (dans l'app ou sur le site) vérifie le lien et propose « Me connecter », avec l'adresse déjà remplie ;
3. le compte s'active à cette connexion, avec le mot de passe.

Le lien seul n'active rien : sinon, quelqu'un qui inscrirait l'adresse d'un autre avec son propre mot de passe récupérerait le compte dès que la victime clique. Le lien est à usage unique et valable 48 h ; « Renvoyer l'email » en envoie un nouveau (une fois par minute). S'inscrire de nouveau sur une adresse pas encore confirmée remplace le compte en attente.

## Ce que le serveur garantit

- Les questions du duel n'arrivent qu'au départ de la manche, et le chrono est mesuré côté serveur.
- « Qui a écrit ça ? » est piloté côté serveur : le client ne reçoit que la phrase affichée, jamais si elle est reformulée ni la version d'origine avant d'avoir répondu. Le chrono est mesuré par le serveur (10 s + 1,5 s de tolérance, au-delà la réponse compte fausse). Le coffre s'ouvre dès que la partie est terminée, gagnée ou non.
- Le score de confiance combine la note de chaque réplique (donnée par Claude en comparant la réponse à la copie, ou à défaut longueur et vocabulaire), la rapidité, la part de phrases reconnues à « Qui a écrit ça ? » et le résumé des capteurs du téléphone. C'est un signal, pas une preuve.

## Hors périmètre du hackathon

- Stockage en mémoire et fichier JSON, pas de base de données.

## Version

Le backend, le site et l'app partagent la même version `X.Y.Z`, mise à jour automatiquement à chaque merge sur `main` (voir CONTRIBUTING.md). `GET /api/health` la renvoie : `{"ok": true, "version": "1.0.2"}`.

## Contribuer

Les commits vont sur `dev`, puis une pull request `dev → main`. Chaque merge sur `main` construit l'APK et publie une release GitHub : voir [CONTRIBUTING.md](CONTRIBUTING.md).
