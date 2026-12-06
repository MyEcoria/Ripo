//! « Qui a écrit ça ? » : l'élève reconnaît (ou non) des phrases de sa copie, 10 s par phrase.

use axum::extract::{Path, State};
use axum::http::StatusCode;
use axum::Json;
use rand::seq::SliceRandom;
use serde::Deserialize;
use serde_json::{json, Value};

use crate::ai::same_sentence;
use crate::auth::{ApiError, Auth};
use crate::db::*;
use crate::presence::Presence;
use crate::routes::{save, student_assignment, ApiResult};

pub const ROUND_MS: u64 = 10_000;
const GRACE_MS: u64 = 1_500;
const MAX_ROUNDS: usize = 6;
const MIN_WORDS: usize = 6;
const MAX_WORDS: usize = 40;
const CORRECT_XP: u32 = 15;
const BONUS_XP: u32 = 10;

/// Phrases de 6 à 40 mots, mélangées, 6 au plus.
pub fn pick_sentences(text: &str) -> Vec<String> {
    let mut all: Vec<String> = text
        // La ponctuation finale est gardée : l'imitation recevra la même (sinon elle se trahit).
        .split_inclusive(['.', '!', '?', '\n'])
        .map(|s| s.trim().to_string())
        .filter(|s| (MIN_WORDS..=MAX_WORDS).contains(&s.split_whitespace().count()))
        .collect();
    all.shuffle(&mut rand::rng());
    all.truncate(MAX_ROUNDS);
    all
}

/// Manches : la moitié (arrondie en bas) reformulée, l'ordre mélangé.
/// `shown[i]` est la version reformulée de `originals[i]` pour les `i < originals.len() / 2`.
pub fn build_rounds(originals: Vec<String>, reformulated: Vec<String>) -> Vec<Round> {
    let mut rounds: Vec<Round> = originals
        .into_iter()
        .enumerate()
        .map(|(i, original)| {
            let alt = reformulated.get(i).filter(|r| !same_sentence(r, &original));
            Round {
                is_original: alt.is_none(),
                shown: alt.cloned().unwrap_or_else(|| original.clone()),
                original,
                ..Round::default()
            }
        })
        .collect();
    rounds.shuffle(&mut rand::rng());
    rounds
}

/// Nombre de bonnes réponses nécessaire pour gagner : les deux tiers, arrondis en haut.
pub fn win_threshold(total: usize) -> usize {
    (2 * total).div_ceil(3)
}

fn answered(r: &Round) -> bool {
    r.ms.is_some()
}

pub fn score(h: &Hunt) -> usize {
    h.rounds.iter().filter(|r| r.correct).count()
}

/// État de la partie, sans jamais révéler la version affichée ni son statut.
pub fn hunt_view(h: &Hunt) -> Value {
    let results: Vec<Value> = h
        .rounds
        .iter()
        .filter(|r| answered(r))
        .map(|r| json!({ "correct": r.correct, "late": r.late, "ms": r.ms }))
        .collect();
    json!({
        "id": h.id, "total": h.rounds.len(), "answered": results.len(), "score": score(h),
        "finished": h.finished, "won": h.won, "xp": h.xp + h.bonus, "bonus": h.bonus,
        "results": results,
    })
}

/// Sert la prochaine manche (sans la relancer si elle est déjà en cours).
pub fn serve_next(h: &mut Hunt, now: u64) -> Result<Value, ApiError> {
    let total = h.rounds.len();
    let index = h
        .rounds
        .iter()
        .position(|r| !answered(r))
        .filter(|_| !h.finished)
        .ok_or_else(|| ApiError::conflict("La partie est terminée."))?;
    let r = &mut h.rounds[index];
    let started = *r.started_ms.get_or_insert(now);
    let left_ms = ROUND_MS.saturating_sub(now.saturating_sub(started));
    let seconds = left_ms.div_ceil(1000);
    Ok(json!({ "index": index + 1, "total": total, "sentence": r.shown, "seconds": seconds }))
}

/// Enregistre une réponse (`None` = temps écoulé). Renvoie (bonne réponse, gain d'XP, résultat).
pub fn apply_answer(h: &mut Hunt, mine: Option<bool>, now: u64) -> Result<(u32, Value), ApiError> {
    let index = h
        .rounds
        .iter()
        .position(|r| !answered(r))
        .filter(|_| !h.finished)
        .ok_or_else(|| ApiError::conflict("La partie est terminée."))?;
    let r = &mut h.rounds[index];
    let started = r
        .started_ms
        .ok_or_else(|| ApiError::conflict("Demande d'abord la phrase."))?;
    let elapsed = now.saturating_sub(started);
    r.late = elapsed > ROUND_MS + GRACE_MS;
    r.answer = mine;
    r.correct = !r.late && mine == Some(r.is_original);
    r.ms = Some(elapsed);
    let mut gain = if r.correct { CORRECT_XP } else { 0 };
    let (correct, late) = (r.correct, r.late);
    let (was_original, original) = (r.is_original, r.original.clone());
    h.xp += gain;
    if h.rounds.iter().all(answered) {
        h.finished = true;
        h.won = score(h) >= win_threshold(h.rounds.len());
        if score(h) == h.rounds.len() {
            h.bonus = BONUS_XP;
            gain += BONUS_XP;
        }
    }
    let v = json!({
        "correct": correct, "late": late, "was_original": was_original,
        "original": original, "state": hunt_view(h),
    });
    Ok((gain, v))
}

/// Phrases de la copie + reformulations : construit les manches d'une nouvelle partie.
async fn new_rounds(st: &AppState, text: &str) -> Result<Vec<Round>, ApiError> {
    let originals = pick_sentences(text);
    if originals.len() < 2 {
        return Err(ApiError(
            StatusCode::UNPROCESSABLE_ENTITY,
            "Ta copie est trop courte pour ce jeu.".into(),
        ));
    }
    let reformulated = st.ai.reformulate(&originals[..originals.len() / 2]).await;
    Ok(build_rounds(originals, reformulated))
}

pub async fn hunt_start(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let text = {
        let db = st.db.lock().unwrap();
        let a = student_assignment(&db, &u, &id)?;
        if !a.hunt {
            return Err(ApiError::bad("Ce devoir n'a pas ce jeu."));
        }
        if db.hunt_for(&id, &u.id).is_some_and(|h| !h.fresh) {
            drop(db);
            return Ok(Json(resume(&st, &id, &u.id)));
        }
        db.submission(&id, &u.id)
            .map(|s| s.text.clone())
            .ok_or_else(|| ApiError::conflict("Envoie d'abord ta copie."))?
    };
    let rounds = new_rounds(&st, &text).await?;
    let mut db = st.db.lock().unwrap();
    if let Some(key) = db.hunt_for(&id, &u.id).map(|h| h.id.clone()) {
        let h = db.hunts.get_mut(&key).unwrap();
        if h.fresh {
            restart_hunt(h, rounds);
        }
        let v = hunt_view(h);
        save(&st, &db);
        return Ok(Json(v));
    }
    let h = Hunt {
        id: new_id(),
        assignment_id: id,
        student_id: u.id,
        rounds,
        ..Hunt::default()
    };
    let v = hunt_view(&h);
    db.hunts.insert(h.id.clone(), h);
    save(&st, &db);
    Ok(Json(v))
}

pub async fn hunt_next(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let mut db = st.db.lock().unwrap();
    still_member(&db, &u, &id)?;
    let h = not_cancelled(own_hunt(&mut db, &id, &u.id)?)?;
    let v = serve_next(h, now_ms())?;
    save(&st, &db);
    Ok(Json(v))
}

/// # L'élève est-il toujours dans la classe du devoir de cette partie ?
///
/// Un élève parti ou retiré ne peut pas finir une partie commencée dans l'ancienne classe.
///
/// ## Raises
/// `403` s'il n'est plus membre ; rien si la partie est introuvable (géré ensuite).
fn still_member(db: &Db, u: &User, hunt_id: &str) -> Result<(), ApiError> {
    match db.hunts.get(hunt_id).filter(|h| h.student_id == u.id) {
        Some(h) => student_assignment(db, u, &h.assignment_id).map(|_| ()),
        None => Ok(()),
    }
}

#[derive(Deserialize)]
pub struct AnswerBody {
    mine: Option<bool>,
    #[serde(default)]
    presence: Option<Presence>,
}

pub async fn hunt_answer(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
    Json(b): Json<AnswerBody>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let mut db = st.db.lock().unwrap();
    still_member(&db, &u, &id)?;
    let h = not_cancelled(own_hunt(&mut db, &id, &u.id)?)?;
    let index = h.rounds.iter().position(|r| !answered(r));
    let (gain, v) = apply_answer(h, b.mine, now_ms())?;
    if let Some(r) = index.and_then(|i| h.rounds.get_mut(i)) {
        r.presence = b.presence.map(Presence::clean);
    }
    let won = h.won;
    if gain > 0 {
        db.add_xp(&u.id, gain);
    }
    if won {
        db.give_badge(&u.id, "Œil de lynx");
    }
    save(&st, &db);
    Ok(Json(v))
}

/// # Annule la partie en cours (l'élève a quitté l'app)
///
/// ## Returns
/// L'XP gagné pendant la partie, à retirer à l'élève ; `None` si aucune partie n'était en cours
/// (aucune phrase montrée, déjà annulée ou terminée). De nouvelles phrases sont tirées au prochain départ.
///
/// ## Example
/// Deux phrases jouées (30 XP) puis l'app quittée : `Some(30)`, la partie repart de zéro.
pub fn cancel_hunt(h: &mut Hunt) -> Option<u32> {
    let started = h.rounds.iter().any(|r| r.started_ms.is_some());
    if h.finished || h.fresh || !started {
        return None;
    }
    let xp = h.xp + h.bonus;
    h.fresh = true;
    h.restarts += 1;
    Some(xp)
}

/// Repart de zéro avec de nouvelles phrases, en gardant l'identifiant et le nombre d'annulations.
fn restart_hunt(h: &mut Hunt, rounds: Vec<Round>) {
    h.rounds = rounds;
    h.xp = 0;
    h.bonus = 0;
    h.finished = false;
    h.won = false;
    h.fresh = false;
}

pub async fn hunt_abandon(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let mut db = st.db.lock().unwrap();
    let removed = cancel_hunt(own_hunt(&mut db, &id, &u.id)?);
    if let Some(xp) = removed {
        db.remove_xp(&u.id, xp);
        save(&st, &db);
    }
    Ok(Json(json!({ "cancelled": removed.is_some() })))
}

/// Partie annulée : il faut la relancer (`hunt/start`) avant de jouer.
fn not_cancelled(h: &mut Hunt) -> Result<&mut Hunt, ApiError> {
    if h.fresh {
        return Err(ApiError::conflict(
            "Partie annulée : relance « Qui a écrit ça ? ».",
        ));
    }
    Ok(h)
}

/// Laisse le temps d'un double chargement avant de considérer une phrase comme quittée.
const RESTART_GRACE_MS: u64 = 1_500;

/// # Une phrase montrée puis quittée sans réponse compte fausse
///
/// À la reprise, l'élève passe donc à une phrase qu'il n'a jamais vue.
///
/// ## Returns
/// `true` si une phrase a été abandonnée.
///
/// ## Example
/// Phrase servie à t = 0, page rechargée à t = 4 s : la phrase est perdue, `h.restarts` vaut 1.
pub fn forfeit_abandoned(h: &mut Hunt, now: u64) -> bool {
    let shown = h
        .rounds
        .iter()
        .find(|r| !answered(r))
        .and_then(|r| r.started_ms);
    let left = !h.finished && shown.is_some_and(|s| now.saturating_sub(s) >= RESTART_GRACE_MS);
    if left && apply_answer(h, None, now).is_ok() {
        h.restarts += 1;
    }
    left
}

/// Reprend la partie de l'élève, en perdant la phrase qu'il avait quittée.
fn resume(st: &AppState, id: &str, uid: &str) -> Value {
    let mut db = st.db.lock().unwrap();
    let Some(key) = db.hunt_for(id, uid).map(|h| h.id.clone()) else {
        return json!({ "error": "Partie introuvable" });
    };
    let h = db.hunts.get_mut(&key).unwrap();
    let left = forfeit_abandoned(h, now_ms());
    let (v, won) = (hunt_view(h), h.won);
    if left {
        if won {
            db.give_badge(uid, "Œil de lynx");
        }
        save(st, &db);
    }
    v
}

/// Partie de l'élève connecté, ou 404.
fn own_hunt<'a>(db: &'a mut Db, id: &str, uid: &str) -> Result<&'a mut Hunt, ApiError> {
    db.hunts
        .get_mut(id)
        .filter(|h| h.student_id == uid)
        .ok_or_else(|| ApiError::not_found("Partie introuvable"))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sentence(n: usize) -> String {
        (0..n)
            .map(|i| format!("mot{i}"))
            .collect::<Vec<_>>()
            .join(" ")
    }

    fn hunt(flags: &[bool]) -> Hunt {
        Hunt {
            id: "h".into(),
            rounds: flags
                .iter()
                .enumerate()
                .map(|(i, &is_original)| Round {
                    original: format!("vraie {i}"),
                    shown: if is_original {
                        format!("vraie {i}")
                    } else {
                        format!("fausse {i}")
                    },
                    is_original,
                    ..Round::default()
                })
                .collect(),
            ..Hunt::default()
        }
    }

    /// Sert puis répond à la manche courante.
    fn play(h: &mut Hunt, mine: Option<bool>, wait_ms: u64) -> Value {
        serve_next(h, 1_000).unwrap();
        apply_answer(h, mine, 1_000 + wait_ms).unwrap().1
    }

    #[test]
    fn cancel_hunt_returns_xp_and_waits_for_a_restart() {
        let mut h = hunt(&[true, false, true]);
        assert_eq!(
            cancel_hunt(&mut h),
            None,
            "aucune phrase montrée : rien à annuler"
        );
        play(&mut h, Some(true), 100);
        assert_eq!(cancel_hunt(&mut h), Some(h.xp));
        assert!(h.fresh);
        assert_eq!(h.restarts, 1);
        assert!(not_cancelled(&mut h).is_err());
        assert_eq!(cancel_hunt(&mut h), None, "déjà annulée");
        restart_hunt(&mut h, hunt(&[false, true]).rounds);
        assert_eq!(
            (h.fresh, h.xp, h.rounds.len(), h.restarts),
            (false, 0, 2, 1)
        );
        assert_eq!(hunt_view(&h)["answered"], json!(0));
    }

    #[test]
    fn finished_hunt_cannot_be_cancelled() {
        let mut h = hunt(&[true]);
        play(&mut h, Some(true), 100);
        assert!(h.finished);
        assert_eq!(cancel_hunt(&mut h), None);
    }

    #[test]
    fn leaving_a_shown_sentence_loses_it_and_moves_on() {
        let mut h = hunt(&[true, false, true]);
        assert!(!forfeit_abandoned(&mut h, 0));
        serve_next(&mut h, 1_000).unwrap();
        assert!(!forfeit_abandoned(&mut h, 1_500));
        assert!(forfeit_abandoned(&mut h, 5_000));
        assert_eq!((h.restarts, score(&h)), (1, 0));
        assert!(!h.rounds[0].correct);
        assert_eq!(serve_next(&mut h, 6_000).unwrap()["index"], json!(2));
    }

    #[test]
    fn leaving_the_last_sentence_finishes_the_game() {
        let mut h = hunt(&[true, true]);
        play(&mut h, Some(true), 100);
        serve_next(&mut h, 1_000).unwrap();
        assert!(forfeit_abandoned(&mut h, 9_000));
        assert!(h.finished);
        assert!(!forfeit_abandoned(&mut h, 20_000));
    }

    #[test]
    fn pick_filters_by_length_and_caps_at_six() {
        let text = format!(
            "Jean Dupont\n{}. {}! {}? court\n{}",
            sentence(6),
            sentence(40),
            sentence(41),
            sentence(5)
        );
        let picked = pick_sentences(&text);
        assert_eq!(picked.len(), 2);
        let many: String = (0..10).map(|_| sentence(8) + ". ").collect();
        assert_eq!(pick_sentences(&many).len(), 6);
        assert!(pick_sentences("Trop court.").len() < 2);
    }

    #[test]
    fn rounds_mix_original_and_reformulated() {
        let originals: Vec<String> = (0..5).map(|i| format!("phrase {i}")).collect();
        let alt: Vec<String> = (0..2).map(|i| format!("autre {i}")).collect();
        let rounds = build_rounds(originals, alt);
        assert_eq!(rounds.iter().filter(|r| !r.is_original).count(), 2);
        assert!(rounds
            .iter()
            .all(|r| r.is_original == (r.shown == r.original)));
    }

    #[test]
    fn identical_reformulation_is_shown_as_original() {
        let rounds = build_rounds(vec!["Le chat dort".into()], vec!["le chat dort !".into()]);
        assert!(rounds[0].is_original);
        assert_eq!(rounds[0].shown, "Le chat dort");
    }

    #[test]
    fn win_threshold_is_two_thirds_rounded_up() {
        assert_eq!(win_threshold(6), 4);
        assert_eq!(win_threshold(5), 4);
        assert_eq!(win_threshold(3), 2);
        assert_eq!(win_threshold(2), 2);
    }

    #[test]
    fn next_does_not_reroll_and_counts_down() {
        let mut h = hunt(&[true, false]);
        let a = serve_next(&mut h, 1_000).unwrap();
        let b = serve_next(&mut h, 4_200).unwrap();
        assert_eq!(a["sentence"], b["sentence"]);
        assert_eq!(a["seconds"], json!(10));
        assert_eq!(b["seconds"], json!(7));
        assert_eq!(serve_next(&mut h, 99_000).unwrap()["seconds"], json!(0));
    }

    #[test]
    fn answer_requires_served_round() {
        let mut h = hunt(&[true]);
        assert!(apply_answer(&mut h, Some(true), 5).is_err());
    }

    #[test]
    fn correct_in_both_cases_and_wrong_otherwise() {
        let mut h = hunt(&[true, false, true, false]);
        let flags: Vec<bool> = h.rounds.iter().map(|r| r.is_original).collect();
        assert_eq!(play(&mut h, Some(flags[0]), 2_000)["correct"], json!(true));
        assert_eq!(play(&mut h, Some(flags[1]), 2_000)["correct"], json!(true));
        assert_eq!(
            play(&mut h, Some(!flags[2]), 2_000)["correct"],
            json!(false)
        );
        assert_eq!(play(&mut h, None, 2_000)["correct"], json!(false));
        assert!(h.finished && !h.won && h.xp == 30 && h.bonus == 0);
    }

    #[test]
    fn late_answer_counts_wrong_after_grace() {
        let mut h = hunt(&[true, true]);
        let ok = play(&mut h, Some(true), 11_500);
        assert_eq!(ok["correct"], json!(true));
        let late = play(&mut h, Some(true), 11_501);
        assert_eq!(
            (late["correct"].clone(), late["late"].clone()),
            (json!(false), json!(true))
        );
    }

    #[test]
    fn perfect_game_finishes_with_bonus_and_no_replay() {
        let mut h = hunt(&[true, true, false]);
        for _ in 0..3 {
            let truth = h
                .rounds
                .iter()
                .find(|r| r.ms.is_none())
                .unwrap()
                .is_original;
            play(&mut h, Some(truth), 500);
        }
        assert!(h.finished && h.won);
        assert_eq!((h.xp, h.bonus), (45, BONUS_XP));
        assert!(serve_next(&mut h, 9).is_err());
        assert!(apply_answer(&mut h, Some(true), 9).is_err());
    }

    #[test]
    fn won_with_two_thirds_correct() {
        let mut h = hunt(&[true, true, true]);
        play(&mut h, Some(true), 100);
        play(&mut h, Some(true), 100);
        let last = play(&mut h, Some(false), 100);
        assert_eq!(last["state"]["score"], json!(2));
        assert!(h.won && h.bonus == 0);
    }

    #[test]
    fn answer_reveals_original_but_view_never_leaks() {
        let mut h = hunt(&[false, true]);
        let before = hunt_view(&h).to_string();
        for leak in ["fausse", "vraie", "is_original", "shown", "original"] {
            assert!(!before.contains(leak), "{leak}");
        }
        let served = serve_next(&mut h, 0).unwrap().to_string();
        assert!(!served.contains("vraie") && !served.contains("original"));
        let first = h.rounds[0].original.clone();
        let r = apply_answer(&mut h, Some(true), 100).unwrap().1;
        assert_eq!(r["original"], json!(first));
        assert!(!r["state"].to_string().contains("shown"));
    }

    #[test]
    fn legacy_hunt_json_has_no_rounds() {
        let h: Hunt = serde_json::from_str(
            r#"{"id":"x","assignment_id":"a","student_id":"s","words":["a"],"faults":{},"fixed":[],"lives":3,"xp":0,"bonus":0,"finished":false,"won":false,"missed_rules":[]}"#,
        )
        .unwrap();
        assert!(h.rounds.is_empty());
    }
}
