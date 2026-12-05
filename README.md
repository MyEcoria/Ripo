# Ripo · Défi puis réplique

Application anti-IA pour les devoirs maison. Le professeur donne un devoir, l'élève photographie sa copie page par page, le texte est extrait, puis l'élève doit prouver qu'il l'a écrite en jouant à deux jeux chronométrés :

- **Le duel** : deux manches (un défi, puis une contre-attaque) avec des questions sur sa propre copie, à l'écrit ou à l'oral.
- **La chasse à l'erreur** : un extrait de sa copie contient 3 fautes glissées par le serveur. Il doit les trouver sans perdre ses 3 cœurs.

Le professeur voit, par devoir, qui a rendu sa copie, qui a joué, où la classe bloque, et un indice de confiance par élève (un signal, pas une preuve de triche).

## Architecture

```
backend/    API Rust (axum), données en mémoire sauvegardées dans data.json
frontend/   React + Vite + TypeScript, d'après la maquette « Défi puis réplique »
```

## Lancer avec Docker

```bash
cp backend/.env.example backend/.env   # optionnel : clé API et modèles
docker compose up --build
```

L'app est sur http://localhost:3000 (changer avec `WEB_PORT`). Deux conteneurs : `backend` (Rust, données dans le volume `ripo-data`) et `frontend` (nginx, qui sert React et relaie `/api` vers le backend).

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

Comptes de démonstration, créés au premier démarrage seulement si `SEED_DEMO=1` (mot de passe `demo1234`) : `eleve@ripo.app` et `prof@ripo.app`. Ne pas activer en production.

### Variables d'environnement du backend

| Variable | Rôle | Défaut |
| --- | --- | --- |
| `ANTHROPIC_API_KEY` | Active la lecture des photos (OCR), des questions du duel et des fautes de la chasse générées par Claude | absente |
| `ANTHROPIC_MODEL` | Modèle par défaut | `claude-sonnet-5-5` |
| `ANTHROPIC_MODEL_OCR`, `_DUEL`, `_HUNT` | Modèle de la lecture des photos, du duel, de la chasse (sinon `ANTHROPIC_MODEL`) | `ANTHROPIC_MODEL` |
| `PORT` | Port de l'API | `8080` |
| `RIPO_DATA` | Fichier de sauvegarde | `data.json` |

Sans clé API : la lecture des photos est indisponible (l'élève peut saisir le texte à la main), et le duel et la chasse utilisent des questions et des fautes générées localement à partir de la copie.

## Ce que le serveur garantit

- Les questions du duel n'arrivent qu'au départ de la manche, et le chrono est mesuré côté serveur.
- La chasse est construite côté serveur : le client ne reçoit jamais la liste des mots fautifs, seulement les mots affichés.
- Le score de confiance combine longueur de la réplique, reprise du vocabulaire de la copie, rapidité et résultat à la chasse. C'est une heuristique simple, à affiner.

## Hors périmètre du hackathon

- Aucun email n'est envoyé : un élève rejoint sa classe en s'inscrivant avec l'adresse saisie par le professeur.
- Stockage en mémoire et fichier JSON, pas de base de données.
