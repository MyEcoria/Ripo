use axum::extract::{Path, State};
use axum::http::StatusCode;
use axum::routing::{get, post};
use axum::{Json, Router};
use serde::Deserialize;
use serde_json::{json, Value};

use crate::account::{
    activate, confirm_route, free_pending, needs_confirmation, new_check, resend_route,
};
use crate::ai::score_answer;
use crate::auth::{check_password_async, hash_password_async, ApiError, Auth};
use crate::classes::{
    accept_invitation, create_class, decline_invitation, invitations, invite, list_classes,
    remove_student,
};
use crate::db::*;
use crate::hunt::{hunt_abandon, hunt_answer, hunt_next, hunt_start};
use crate::presence::{self, Presence};

pub type ApiResult = Result<Json<Value>, ApiError>;

pub const DUEL_SECONDS: u32 = 60;
const DUEL_ROUND_XP: u32 = 50;
pub const MAX_NAME: usize = 100;
const MAX_ANSWER: usize = 2_000;
const MAX_PAGE: usize = 20_000;
const MAX_EMAILS: usize = 200;

pub fn router(state: AppState) -> Router {
    Router::new()
        .route("/api/health", get(health))
        .route("/api/auth/register", post(register))
        .route("/api/auth/login", post(login))
        .route("/api/auth/confirm", post(confirm_route))
        .route("/api/auth/resend", post(resend_route))
        .route("/api/me", get(me))
        .route("/api/classes", get(list_classes).post(create_class))
        .route("/api/classes/{id}/invite", post(invite))
        .route("/api/classes/{id}/remove", post(remove_student))
        .route("/api/classes/{id}/accept", post(accept_invitation))
        .route("/api/classes/{id}/decline", post(decline_invitation))
        .route("/api/invitations", get(invitations))
        .route(
            "/api/assignments",
            get(list_assignments).post(create_assignment),
        )
        .route("/api/assignments/{id}/submission", post(submit_copy))
        .route("/api/assignments/{id}/status", get(status))
        .route("/api/assignments/{id}/duel/start", post(duel_start))
        .route("/api/assignments/{id}/duel/answer", post(duel_answer))
        .route("/api/assignments/{id}/duel/abandon", post(duel_abandon))
        .route("/api/assignments/{id}/hunt/start", post(hunt_start))
        .route("/api/assignments/{id}/reward", get(reward))
        .route("/api/assignments/{id}/tracking", get(tracking))
        .route("/api/hunts/{id}/next", post(hunt_next))
        .route("/api/hunts/{id}/answer", post(hunt_answer))
        .route("/api/hunts/{id}/abandon", post(hunt_abandon))
        .with_state(state)
}

// ---------- vues ----------

fn user_view(u: &User) -> Value {
    json!({
        "id": u.id, "name": u.name, "email": u.email, "role": u.role,
        "xp": u.xp, "level": u.xp / XP_PER_LEVEL + 1, "xp_in_level": u.xp % XP_PER_LEVEL,
        "xp_per_level": XP_PER_LEVEL, "streak": u.streak, "badges": u.badges,
        "subject": u.subject, "school": u.school,
    })
}

fn valid_email(e: &str) -> bool {
    let mut p = e.split('@');
    matches!((p.next(), p.next(), p.next()), (Some(a), Some(b), None) if !a.is_empty() && b.contains('.') && !e.contains(' '))
}

/// Refuse (400) un texte de plus de `max` caractères.
pub fn check_len(text: &str, max: usize, what: &str) -> Result<(), ApiError> {
    if text.chars().count() > max {
        return Err(ApiError::bad(&format!(
            "{what} : {max} caractères maximum."
        )));
    }
    Ok(())
}

pub fn parse_emails(list: &[String]) -> Result<Vec<String>, ApiError> {
    let mut out: Vec<String> = vec![];
    for e in list
        .iter()
        .flat_map(|s| s.split(|c: char| c.is_whitespace() || c == ',' || c == ';'))
    {
        let e = e.trim().to_lowercase();
        if e.is_empty() {
            continue;
        }
        if !valid_email(&e) {
            return Err(ApiError(
                StatusCode::BAD_REQUEST,
                format!("Adresse non valide : {e}"),
            ));
        }
        if !out.contains(&e) {
            out.push(e);
        }
        if out.len() > MAX_EMAILS {
            return Err(ApiError::bad(&format!("{MAX_EMAILS} adresses maximum.")));
        }
    }
    Ok(out)
}

pub fn save(st: &AppState, db: &Db) {
    db.save(&st.path);
}

// ---------- auth ----------

#[derive(Deserialize)]
struct RegisterBody {
    first_name: String,
    last_name: String,
    email: String,
    password: String,
    role: Role,
    #[serde(default)]
    subject: String,
    #[serde(default)]
    school: String,
}

/// Vrai pour les caractères invisibles ou de direction bidi (zero-width, U+202A–202E, U+2066–2069, U+FEFF).
fn is_hidden_char(c: char) -> bool {
    matches!(c, '\u{200B}'..='\u{200F}' | '\u{202A}'..='\u{202E}' | '\u{2066}'..='\u{2069}' | '\u{FEFF}')
}

/// Vérifie qu'un texte nettoyé n'est pas vide (si `required`) et ne dépasse pas `max` caractères.
fn clean_field(value: &str, max: usize, required: Option<&str>) -> Result<String, ApiError> {
    let v = value.trim().to_string();
    if v.chars().any(|c| c.is_control() || is_hidden_char(c)) {
        return Err(ApiError::bad("Caractères non autorisés."));
    }
    if let Some(msg) = required {
        if v.is_empty() {
            return Err(ApiError::bad(msg));
        }
    }
    if v.chars().count() > max {
        return Err(ApiError::bad("Un des champs est trop long."));
    }
    Ok(v)
}

/// Valide et nettoie le corps d'inscription : (prénom, nom, email, matière, établissement).
fn validate_register(
    b: &RegisterBody,
) -> Result<(String, String, String, String, String), ApiError> {
    let first = clean_field(&b.first_name, 60, Some("Écrivez votre prénom."))?;
    let last = clean_field(&b.last_name, 60, Some("Écrivez votre nom."))?;
    let email = clean_field(&b.email, 254, None)?.to_lowercase();
    if !valid_email(&email) {
        return Err(ApiError::bad("Écrivez une adresse email valide."));
    }
    let pw_len = b.password.chars().count();
    if pw_len < 8 {
        return Err(ApiError::bad(
            "Le mot de passe doit avoir au moins 8 caractères.",
        ));
    }
    if pw_len > 128 {
        return Err(ApiError::bad("Le mot de passe est trop long."));
    }
    let teacher = b.role == Role::Teacher;
    let subject = if teacher {
        clean_field(
            &b.subject,
            60,
            Some("Écrivez la matière que vous enseignez."),
        )?
    } else {
        String::new()
    };
    let school = if teacher {
        clean_field(&b.school, 120, None)?
    } else {
        String::new()
    };
    Ok((first, last, email, subject, school))
}

async fn register(State(st): State<AppState>, Json(b): Json<RegisterBody>) -> ApiResult {
    let (first, last, email, subject, school) = validate_register(&b)?;
    let hash = hash_password_async(b.password.clone()).await;
    let at = now();
    let mut db = st.db.lock().unwrap();
    // Un compte jamais confirmé est remplacé : seul le titulaire de l'adresse pourra l'activer.
    free_pending(&mut db, &email, at)?;
    if db.user_by_email(&email).is_some() {
        return Err(ApiError::conflict(
            "Un compte existe déjà avec cette adresse.",
        ));
    }
    let check = needs_confirmation(&st.mail).then(|| new_check(at));
    if check.is_some() && !st.mail.reserve_confirmation(at / 3600) {
        return Err(ApiError(
            StatusCode::TOO_MANY_REQUESTS,
            "Trop d'inscriptions en ce moment : réessaie dans une heure.".into(),
        ));
    }
    let user = User {
        id: new_id(),
        name: format!("{first} {last}"),
        email,
        pass_hash: hash,
        role: b.role,
        xp: 0,
        streak: 0,
        last_day: 0,
        badges: vec![],
        subject,
        school,
        check,
    };
    let invitations = db
        .classes
        .iter()
        .filter(|c| c.status_of(&user.email) == Some(MemberStatus::Invited))
        .count();
    let link = user.check.as_ref().map(|c| c.token.clone());
    let welcome = crate::mail::welcome(
        &st.mail,
        &first,
        user.role == Role::Teacher,
        invitations,
        link.as_deref(),
    );
    let to = user.email.clone();
    let reply = if link.is_some() {
        json!({ "pending": true, "email": to })
    } else {
        let token = new_id();
        db.sessions.insert(token.clone(), user.id.clone());
        json!({ "token": token, "user": user_view(&user) })
    };
    db.users.insert(user.id.clone(), user);
    save(&st, &db);
    drop(db);
    st.mail.send(&to, welcome);
    Ok(Json(reply))
}

#[derive(Deserialize)]
struct LoginBody {
    email: String,
    password: String,
    /// Jeton du lien de confirmation : active le compte à cette connexion.
    #[serde(default)]
    confirm_token: Option<String>,
}

/// Hash d'un mot de passe inconnu : une adresse sans compte coûte le même temps qu'un mauvais
/// mot de passe (le temps de réponse ne révèle pas les comptes).
fn dummy_hash() -> &'static str {
    static HASH: std::sync::OnceLock<String> = std::sync::OnceLock::new();
    HASH.get_or_init(|| crate::auth::hash_password("ripo-pas-de-compte"))
}

/// Vrai si le mot de passe (128 caractères max, avant Argon2) correspond à l'utilisateur.
async fn login_ok(password: &str, user: Option<&User>) -> bool {
    match user {
        Some(u) if password.chars().count() <= 128 => {
            check_password_async(password.to_string(), u.pass_hash.clone()).await
        }
        None if password.chars().count() <= 128 => {
            // Même coût qu'un vrai essai, toujours refusé.
            let hash = tokio::task::spawn_blocking(|| dummy_hash().to_string())
                .await
                .unwrap_or_default();
            let _ = check_password_async(password.to_string(), hash).await;
            false
        }
        _ => false,
    }
}

async fn login(State(st): State<AppState>, Json(b): Json<LoginBody>) -> ApiResult {
    let email = b.email.trim().to_lowercase();
    let user = { st.db.lock().unwrap().user_by_email(&email).cloned() };
    let ok = login_ok(&b.password, user.as_ref()).await;
    if !ok {
        return Err(ApiError(
            StatusCode::UNAUTHORIZED,
            "Email ou mot de passe incorrect.".into(),
        ));
    }
    let mut user = user.unwrap();
    let mut db = st.db.lock().unwrap();
    if user.check.is_some() {
        let Some(link) = b.confirm_token.as_deref() else {
            return Err(ApiError(
                StatusCode::FORBIDDEN,
                "Confirme d'abord ton adresse email : ouvre le lien reçu à la création du compte."
                    .into(),
            ));
        };
        let stored = db
            .users
            .get_mut(&user.id)
            .ok_or_else(|| ApiError::bad("Compte introuvable."))?;
        activate(stored, link.trim(), now())?;
        user = stored.clone();
    }
    let token = new_id();
    db.sessions.insert(token.clone(), user.id.clone());
    save(&st, &db);
    Ok(Json(json!({ "token": token, "user": user_view(&user) })))
}

async fn me(auth: Auth) -> ApiResult {
    Ok(Json(user_view(&auth.0)))
}

// ---------- devoirs ----------

fn assignment_view(db: &Db, a: &Assignment, student: Option<&User>) -> Value {
    let class = db.classes.iter().find(|c| c.id == a.class_id);
    let teacher = db.users.get(&a.teacher_id);
    let mut v = json!({
        "id": a.id, "class_id": a.class_id, "class_name": class.map(|c| c.name.clone()),
        "teacher_name": teacher.map(|t| t.name.clone()), "kind": a.kind, "title": a.title,
        "instructions": a.instructions, "due": a.due, "duel": a.duel, "hunt": a.hunt,
        "answer_mode": a.answer_mode,
    });
    if let Some(s) = student {
        v["has_submission"] = json!(db.submission(&a.id, &s.id).is_some());
        v["duel_done"] = json!(db
            .duel(&a.id, &s.id)
            .map(|d| d.answers.len() >= 2)
            .unwrap_or(false));
        v["hunt_done"] = json!(db
            .hunt_for(&a.id, &s.id)
            .map(|h| h.finished)
            .unwrap_or(false));
    }
    v
}

async fn list_assignments(State(st): State<AppState>, auth: Auth) -> ApiResult {
    let u = auth.0;
    let db = st.db.lock().unwrap();
    let mut list: Vec<&Assignment> = db
        .assignments
        .iter()
        .filter(|a| match u.role {
            Role::Teacher => a.teacher_id == u.id,
            Role::Student => db.is_member(&a.class_id, &u.email),
        })
        .collect();
    list.sort_by(|a, b| a.due.cmp(&b.due));
    let out: Vec<Value> = list
        .into_iter()
        .map(|a| {
            assignment_view(
                &db,
                a,
                if u.role == Role::Student {
                    Some(&u)
                } else {
                    None
                },
            )
        })
        .collect();
    Ok(Json(json!(out)))
}

#[derive(Deserialize)]
struct AssignmentBody {
    class_id: String,
    kind: String,
    title: String,
    #[serde(default)]
    instructions: String,
    due: String,
    duel: bool,
    hunt: bool,
    #[serde(default = "default_mode")]
    answer_mode: String,
}

fn default_mode() -> String {
    "Au choix".into()
}

/// Vérifie la longueur des champs texte d'un devoir.
fn check_assignment_lens(b: &AssignmentBody) -> Result<(), ApiError> {
    check_len(&b.title, MAX_ANSWER, "Sujet")?;
    check_len(&b.instructions, MAX_PAGE, "Consignes")?;
    check_len(&b.kind, MAX_NAME, "Type")?;
    check_len(&b.due, MAX_NAME, "Échéance")?;
    check_len(&b.answer_mode, MAX_NAME, "Mode de réponse")
}

async fn create_assignment(
    State(st): State<AppState>,
    auth: Auth,
    Json(b): Json<AssignmentBody>,
) -> ApiResult {
    let u = auth.require(Role::Teacher)?;
    if b.title.trim().is_empty() {
        return Err(ApiError::bad("Écrivez un sujet avant d'envoyer."));
    }
    check_assignment_lens(&b)?;
    if !b.duel && !b.hunt {
        return Err(ApiError::bad("Choisissez au moins un jeu."));
    }
    let mut db = st.db.lock().unwrap();
    if !db
        .classes
        .iter()
        .any(|c| c.id == b.class_id && c.teacher_id == u.id)
    {
        return Err(ApiError::not_found("Classe introuvable"));
    }
    let a = Assignment {
        id: new_id(),
        class_id: b.class_id,
        teacher_id: u.id,
        kind: b.kind,
        title: b.title.trim().to_string(),
        instructions: b.instructions,
        due: b.due,
        duel: b.duel,
        hunt: b.hunt,
        answer_mode: b.answer_mode,
        created: now(),
    };
    let v = assignment_view(&db, &a, None);
    db.assignments.push(a);
    save(&st, &db);
    Ok(Json(v))
}

pub fn student_assignment(db: &Db, u: &User, id: &str) -> Result<Assignment, ApiError> {
    let a = db
        .assignments
        .iter()
        .find(|a| a.id == id)
        .ok_or_else(|| ApiError::not_found("Devoir introuvable"))?;
    if !db.is_member(&a.class_id, &u.email) {
        return Err(ApiError::forbidden());
    }
    Ok(a.clone())
}

// ---------- copie ----------

#[derive(Deserialize)]
struct PageBody {
    image: Option<String>,
    text: Option<String>,
}

#[derive(Deserialize)]
struct SubmissionBody {
    pages: Vec<PageBody>,
}

async fn submit_copy(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
    Json(b): Json<SubmissionBody>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    {
        let db = st.db.lock().unwrap();
        student_assignment(&db, &u, &id)?;
    }
    if b.pages.is_empty() || b.pages.len() > 8 {
        return Err(ApiError::bad("Envoie entre 1 et 8 pages."));
    }
    let mut texts = vec![];
    for (i, p) in b.pages.iter().enumerate() {
        let typed = p.text.as_deref().map(str::trim).unwrap_or("");
        let t = if !typed.is_empty() {
            typed.to_string()
        } else if let Some(img) = &p.image {
            st.ai.ocr(img).await.map_err(|e| {
                ApiError(
                    StatusCode::SERVICE_UNAVAILABLE,
                    format!("Page {} : {e}", i + 1),
                )
            })?
        } else {
            String::new()
        };
        check_len(&t, MAX_PAGE, &format!("Page {}", i + 1))?;
        texts.push(t.trim().to_string());
    }
    let text = texts.join("\n");
    if text.split_whitespace().count() < 15 {
        return Err(ApiError(StatusCode::UNPROCESSABLE_ENTITY, "Je n'arrive pas à lire assez de texte. Reprends les photos ou saisis le texte à la main.".into()));
    }
    let mut db = st.db.lock().unwrap();
    // Une nouvelle copie remplace l'ancienne et remet les jeux à zéro.
    db.submissions
        .retain(|s| !(s.assignment_id == id && s.student_id == u.id));
    db.duels
        .retain(|d| !(d.assignment_id == id && d.student_id == u.id));
    db.hunts
        .retain(|_, h| !(h.assignment_id == id && h.student_id == u.id));
    db.submissions.push(Submission {
        assignment_id: id,
        student_id: u.id,
        pages: texts.clone(),
        text: text.clone(),
    });
    save(&st, &db);
    Ok(Json(
        json!({ "pages": texts.len(), "words": text.split_whitespace().count() }),
    ))
}

async fn status(State(st): State<AppState>, auth: Auth, Path(id): Path<String>) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let db = st.db.lock().unwrap();
    let a = student_assignment(&db, &u, &id)?;
    let sub = db.submission(&id, &u.id);
    let duel = db.duel(&id, &u.id);
    let hunt = db.hunt_for(&id, &u.id);
    Ok(Json(json!({
        "assignment": assignment_view(&db, &a, Some(&u)),
        "pages": sub.map(|s| s.pages.len()).unwrap_or(0),
        "duel_rounds_done": duel.map(|d| d.answers.len()).unwrap_or(0),
        "hunt_finished": hunt.map(|h| h.finished).unwrap_or(false),
        "hunt_won": hunt.map(|h| h.won).unwrap_or(false),
    })))
}

// ---------- duel ----------

async fn duel_start(State(st): State<AppState>, auth: Auth, Path(id): Path<String>) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let (title, text, existing) = {
        let db = st.db.lock().unwrap();
        let a = student_assignment(&db, &u, &id)?;
        if !a.duel {
            return Err(ApiError::bad("Ce devoir n'a pas de duel."));
        }
        let sub = db
            .submission(&id, &u.id)
            .ok_or_else(|| ApiError::conflict("Envoie d'abord ta copie."))?;
        (a.title, sub.text.clone(), db.duel(&id, &u.id).cloned())
    };
    let t = now();
    let restart = existing.as_ref().is_some_and(|d| abandoned(d, t));
    let fresh = existing.as_ref().is_some_and(|d| d.fresh);
    let questions = match &existing {
        Some(_) if !restart && !fresh => None,
        _ => {
            let seen = existing
                .as_ref()
                .map(|d| d.questions.clone())
                .unwrap_or_default();
            Some(st.ai.duel_questions(&title, &text, &seen).await)
        }
    };
    // Création et lecture sous un seul verrou : une copie renvoyée entre-temps ne peut rien casser.
    let mut db = st.db.lock().unwrap();
    match (db.duel(&id, &u.id).is_some(), questions) {
        (false, Some(questions)) => db.duels.push(Duel {
            assignment_id: id.clone(),
            student_id: u.id.clone(),
            questions,
            answers: vec![],
            round_started: None,
            xp: 0,
            restarts: 0,
            fresh: false,
        }),
        (true, Some(questions)) => {
            let started = existing.and_then(|d| d.round_started);
            if let Some(d) = db
                .duel_mut(&id, &u.id)
                .filter(|d| d.round_started == started)
            {
                if d.fresh {
                    d.questions = questions;
                    d.fresh = false;
                } else {
                    restart_round(d, questions);
                }
            }
        }
        _ => {}
    }
    let d = db
        .duel_mut(&id, &u.id)
        .ok_or_else(|| ApiError::conflict("Relance le duel."))?;
    let mut v = duel_round_view(d)?;
    v["restarted"] = json!(restart);
    save(&st, &db);
    Ok(Json(v))
}

/// Laisse le temps d'un double appui avant de considérer une manche comme quittée.
const RESTART_GRACE_SECS: u64 = 2;

/// La manche en cours a été montrée puis quittée sans réponse (page fermée ou rechargée).
fn abandoned(d: &Duel, now: u64) -> bool {
    d.answers.len() < 2
        && d.round_started
            .is_some_and(|s| now.saturating_sub(s) >= RESTART_GRACE_SECS)
}

/// # Annule la tentative de duel en cours (l'élève a quitté l'app)
///
/// ## Returns
/// L'XP gagné pendant la tentative, à retirer à l'élève ; `None` si aucun duel n'était en cours
/// (pas commencé, déjà annulé ou terminé).
///
/// ## Example
/// Une manche répondue (50 XP) puis l'app quittée : réponses effacées, `Some(50)`, nouvelles questions au départ.
fn cancel_duel(d: &mut Duel) -> Option<u32> {
    let in_progress = d.answers.len() < 2 && (!d.answers.is_empty() || d.round_started.is_some());
    if !in_progress {
        return None;
    }
    let xp = d.xp;
    d.answers.clear();
    d.xp = 0;
    d.round_started = None;
    d.fresh = true;
    d.restarts += 1;
    Some(xp)
}

async fn duel_abandon(State(st): State<AppState>, auth: Auth, Path(id): Path<String>) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let mut db = st.db.lock().unwrap();
    let removed = db.duel_mut(&id, &u.id).and_then(cancel_duel);
    if let Some(xp) = removed {
        db.remove_xp(&u.id, xp);
        save(&st, &db);
    }
    Ok(Json(json!({ "cancelled": removed.is_some() })))
}

/// Remplace la question quittée (et la suivante) par de nouvelles questions tirées au sort.
fn restart_round(d: &mut Duel, fresh: Vec<String>) {
    let done = d.answers.len();
    d.questions.truncate(done);
    d.questions.extend(fresh.into_iter().skip(done));
    d.round_started = None;
    d.restarts += 1;
}

/// Démarre (si besoin) la manche en cours et décrit son état.
fn duel_round_view(d: &mut Duel) -> Result<Value, ApiError> {
    if d.answers.len() >= 2 {
        return Ok(json!({ "done": true, "xp": d.xp }));
    }
    let question = d
        .questions
        .get(d.answers.len())
        .cloned()
        .ok_or_else(|| ApiError::conflict("Relance le duel."))?;
    let t = now();
    let started = *d.round_started.get_or_insert(t);
    let remaining = DUEL_SECONDS.saturating_sub(t.saturating_sub(started) as u32);
    Ok(json!({
        "done": false, "round": d.answers.len() + 1, "question": question,
        "seconds": DUEL_SECONDS, "remaining": remaining,
    }))
}

#[derive(Deserialize)]
struct AnswerBody {
    answer: String,
    #[serde(default)]
    presence: Option<Presence>,
}

/// Ce qu'il faut pour noter une réplique, lu sous le verrou puis relâché avant l'appel à l'IA.
struct PendingAnswer {
    copy: String,
    question: String,
    round: usize,
    secs: u32,
    late: bool,
}

/// Vérifie que la manche est ouverte et fige le temps de réponse (mesuré à l'arrivée de la réplique).
fn pending_answer(db: &Db, id: &str, uid: &str) -> Result<PendingAnswer, ApiError> {
    let copy = db
        .submission(id, uid)
        .map(|s| s.text.clone())
        .ok_or_else(|| ApiError::conflict("Envoie d'abord ta copie."))?;
    let d = db
        .duel(id, uid)
        .ok_or_else(|| ApiError::conflict("Lance d'abord le duel."))?;
    let started = d
        .round_started
        .ok_or_else(|| ApiError::conflict("Lance d'abord la manche."))?;
    let round = d.answers.len();
    if round >= 2 {
        return Err(ApiError::conflict("Duel déjà terminé."));
    }
    let secs = now().saturating_sub(started) as u32;
    Ok(PendingAnswer {
        copy,
        question: d.questions.get(round).cloned().unwrap_or_default(),
        round,
        secs,
        late: secs > DUEL_SECONDS + 3,
    })
}

/// Note finale d'une réplique : l'avis de l'IA pèse 85 %, la rapidité 15 % ; sans IA, la note locale.
fn answer_score(verdict: Option<&(u32, String)>, answer: &str, p: &PendingAnswer) -> f32 {
    match verdict {
        Some((s, _)) => 0.85 * (*s as f32 / 100.0) + if p.late { 0.0 } else { 0.15 },
        None => score_answer(answer, &p.copy, p.secs, DUEL_SECONDS),
    }
}

async fn duel_answer(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
    Json(b): Json<AnswerBody>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let answer = b.answer.trim().to_string();
    if answer.is_empty() {
        return Err(ApiError::bad("Écris ta réplique avant d'envoyer."));
    }
    check_len(&answer, MAX_ANSWER, "Réplique")?;
    let p = {
        let db = st.db.lock().unwrap();
        student_assignment(&db, &u, &id)?;
        pending_answer(&db, &id, &u.id)?
    };
    let verdict = st
        .ai
        .judge_answer(&p.copy, &p.question, p.round, &answer)
        .await;
    let score = answer_score(verdict.as_ref(), &answer, &p);

    let mut db = st.db.lock().unwrap();
    let d = db
        .duel_mut(&id, &u.id)
        .ok_or_else(|| ApiError::conflict("Lance d'abord le duel."))?;
    // Une autre réplique a été enregistrée pendant la correction : on ne compte pas deux fois la manche.
    if d.answers.len() != p.round || d.round_started.is_none() {
        return Err(ApiError::conflict(
            "Réplique déjà envoyée pour cette manche.",
        ));
    }
    d.answers.push(DuelAnswer {
        text: answer,
        secs: p.secs,
        score,
        late: p.late,
        ai_score: verdict.as_ref().map(|v| v.0),
        verdict: verdict.map(|v| v.1),
        presence: b.presence.map(Presence::clean),
    });
    d.round_started = None;
    d.xp += DUEL_ROUND_XP;
    let done = d.answers.len() >= 2;
    let total = d.xp;
    db.add_xp(&u.id, DUEL_ROUND_XP);
    if done {
        db.give_badge(&u.id, "Duelliste");
    }
    save(&st, &db);
    Ok(Json(
        json!({ "done": done, "gained": DUEL_ROUND_XP, "xp": total, "late": p.late }),
    ))
}

// ---------- coffre ----------

async fn reward(State(st): State<AppState>, auth: Auth, Path(id): Path<String>) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let db = st.db.lock().unwrap();
    let a = student_assignment(&db, &u, &id)?;
    let duel = db.duel(&id, &u.id);
    let hunt = db.hunt_for(&id, &u.id);
    let duel_done = !a.duel || duel.map(|d| d.answers.len() >= 2).unwrap_or(false);
    let hunt_done = !a.hunt || hunt.map(|h| h.finished).unwrap_or(false);
    let duel_xp = duel.map(|d| d.xp).unwrap_or(0);
    let hunt_xp = hunt.map(|h| h.xp).unwrap_or(0);
    let bonus = hunt.map(|h| h.bonus).unwrap_or(0);
    let user = db.users.get(&u.id).unwrap();
    Ok(Json(json!({
        "ready": duel_done && hunt_done, "duel_xp": duel_xp, "hunt_xp": hunt_xp, "bonus": bonus,
        "total": duel_xp + hunt_xp + bonus, "user": user_view(user),
    })))
}

// ---------- santé ----------

/// Version du backend, celle de `Cargo.toml` (écrite par la release à chaque merge sur main).
pub const VERSION: &str = env!("CARGO_PKG_VERSION");

/// # État du serveur
///
/// ## Returns
/// `{"ok": true, "version": "X.Y.Z"}`, sans authentification.
///
/// ## Example
/// `GET /api/health` → `{"ok":true,"version":"1.0.2"}`
async fn health() -> Json<Value> {
    Json(json!({ "ok": true, "version": VERSION }))
}

// ---------- suivi professeur ----------

fn confidence(duel: Option<&Duel>, hunt: Option<&Hunt>) -> Option<u32> {
    // Il faut avoir joué le duel pour avoir une estimation ; « Qui a écrit ça ? » l'affine.
    let d = duel.filter(|d| d.answers.len() >= 2)?;
    let duel_score = d.answers.iter().map(|a| a.score).sum::<f32>() / d.answers.len() as f32;
    let score = match hunt.filter(|h| h.finished && !h.rounds.is_empty()) {
        Some(h) => {
            let hs = crate::hunt::score(h) as f32 / h.rounds.len() as f32;
            0.6 * duel_score + 0.4 * hs
        }
        None => duel_score,
    };
    let factor = presence_check(duel, hunt).factor;
    Some(((score * factor).clamp(0.0, 1.0) * 100.0).round() as u32)
}

/// Bilan des capteurs sur toutes les manches jouées du duel et de « Qui a écrit ça ? ».
fn presence_check(duel: Option<&Duel>, hunt: Option<&Hunt>) -> presence::Check {
    let mut rounds: Vec<Option<Presence>> = vec![];
    let mut restarts = 0;
    if let Some(d) = duel {
        rounds.extend(d.answers.iter().map(|a| a.presence));
        restarts += d.restarts;
    }
    if let Some(h) = hunt {
        rounds.extend(
            h.rounds
                .iter()
                .filter(|r| r.ms.is_some())
                .map(|r| r.presence),
        );
        restarts += h.restarts;
    }
    presence::check(&rounds, restarts)
}

/// Sous cette note de l'IA, la réplique ne montre pas que l'élève connaît sa copie.
const WEAK_ANSWER: u32 = 40;

/// Pour le professeur : chaque question, la réplique et l'avis de l'IA.
fn duel_detail(d: &Duel) -> Vec<Value> {
    d.answers
        .iter()
        .enumerate()
        .map(|(i, a)| {
            json!({
                "question": d.questions.get(i).cloned().unwrap_or_default(),
                "answer": a.text, "secs": a.secs, "late": a.late,
                "score": a.ai_score, "verdict": a.verdict,
                "presence": a.presence.and_then(|p| p.score()).map(|p| (p * 100.0).round() as u32),
            })
        })
        .collect()
}

async fn tracking(State(st): State<AppState>, auth: Auth, Path(id): Path<String>) -> ApiResult {
    let u = auth.require(Role::Teacher)?;
    let db = st.db.lock().unwrap();
    let a = db
        .assignments
        .iter()
        .find(|a| a.id == id && a.teacher_id == u.id)
        .ok_or_else(|| ApiError::not_found("Devoir introuvable"))?;
    let class = db
        .classes
        .iter()
        .find(|c| c.id == a.class_id)
        .ok_or_else(|| ApiError::not_found("Classe introuvable"))?;
    let (mut copies, mut duels_done, mut hunts_done) = (0, 0, 0);
    let mut confs: Vec<u32> = vec![];
    let mut rows = vec![];
    let mut active = 0;
    for m in class.latest() {
        let email = &m.email;
        let student = db.user_by_email(email);
        let name = student
            .map(|s| s.name.clone())
            .unwrap_or_else(|| email.split('@').next().unwrap_or(email).to_string());
        let (sub, duel, hunt) = match student {
            Some(s) => (
                db.submission(&id, &s.id),
                db.duel(&id, &s.id),
                db.hunt_for(&id, &s.id),
            ),
            None => (None, None, None),
        };
        let left = m.status == MemberStatus::Left;
        let worked = sub.is_some() || duel.is_some() || hunt.is_some();
        match m.status {
            MemberStatus::Active => active += 1,
            MemberStatus::Left if worked => {}
            _ => continue,
        }
        if sub.is_some() {
            copies += 1;
        }
        let duel_ok = duel.map(|d| d.answers.len() >= 2).unwrap_or(false);
        if duel_ok {
            duels_done += 1;
        }
        if hunt.map(|h| h.finished).unwrap_or(false) {
            hunts_done += 1;
        }
        let conf = confidence(duel, hunt);
        let presence = presence_check(duel, hunt);
        if let Some(c) = conf {
            confs.push(c);
        }
        let note = if sub.is_none() {
            "Copie non envoyée"
        } else if duel.is_none() && hunt.is_none() {
            "Jeux pas encore joués"
        } else if duel
            .map(|d| {
                d.answers
                    .iter()
                    .any(|x| x.ai_score.is_some_and(|s| s < WEAK_ANSWER))
            })
            .unwrap_or(false)
        {
            "Réplique sans lien avec la copie"
        } else if let Some(n) = presence.note {
            n
        } else if duel
            .map(|d| {
                d.answers
                    .iter()
                    .any(|x| x.text.split_whitespace().count() < 8)
            })
            .unwrap_or(false)
        {
            "Réplique très courte"
        } else if duel
            .map(|d| d.answers.iter().any(|x| x.late))
            .unwrap_or(false)
        {
            "Réponse hors temps"
        } else if hunt.map(|h| h.finished && !h.won).unwrap_or(false) {
            "Peu de phrases reconnues"
        } else {
            "—"
        };
        rows.push(json!({
            "name": name, "email": email,
            "copy": sub.map(|s| format!("Reçue · {} page{}", s.pages.len(), if s.pages.len() > 1 { "s" } else { "" })).unwrap_or_else(|| "En attente".into()),
            "replies": duel.map(|d| format!("{} / 2", d.answers.len())).unwrap_or_else(|| "—".into()),
            "recognized": hunt.filter(|h| h.finished).map(|h| format!("{} / {}", crate::hunt::score(h), h.rounds.len())).unwrap_or_else(|| "—".into()),
            "confidence": conf, "note": note, "presence": presence.percent,
            "left": left, "left_at": m.left_at,
            "duel": duel.map(duel_detail).unwrap_or_default(),
        }));
    }
    let avg = if confs.is_empty() {
        None
    } else {
        Some(confs.iter().sum::<u32>() / confs.len() as u32)
    };
    Ok(Json(json!({
        "assignment": assignment_view(&db, a, None),
        "stats": {
            "copies": copies, "students": active, "duels_done": duels_done,
            "hunts_done": hunts_done, "avg_confidence": avg, "evaluated": confs.len(),
        },
        "students": rows,
    })))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::auth::hash_password;

    fn body(role: Role) -> RegisterBody {
        RegisterBody {
            first_name: "Alice".into(),
            last_name: "Martin".into(),
            email: "Alice@Example.com".into(),
            password: "motdepasse".into(),
            role,
            subject: "Maths".into(),
            school: "Lycée Hugo".into(),
        }
    }

    fn ok(b: &RegisterBody) -> (String, String, String, String, String) {
        match validate_register(b) {
            Ok(v) => v,
            Err(e) => panic!("refusé à tort : {}", e.1),
        }
    }

    fn err_msg(b: &RegisterBody) -> String {
        let e = validate_register(b).expect_err("doit être refusé");
        assert_eq!(e.0, StatusCode::BAD_REQUEST);
        e.1
    }

    #[test]
    fn rejects_control_and_hidden_chars() {
        for bad in [
            "Al\u{0}ice",
            "Al\nice",
            "Al\u{200B}ice",
            "Al\u{202E}ice",
            "Al\u{2066}ice",
            "\u{FEFF}Alice",
        ] {
            let mut b = body(Role::Student);
            b.first_name = bad.into();
            assert_eq!(err_msg(&b), "Caractères non autorisés.");
        }
        let mut b = body(Role::Teacher);
        b.subject = "Ma\u{200F}ths".into();
        assert_eq!(err_msg(&b), "Caractères non autorisés.");
    }

    #[tokio::test]
    async fn login_rejects_long_password() {
        let u = User {
            id: "1".into(),
            name: "A".into(),
            email: "a@b.fr".into(),
            pass_hash: hash_password(&"a".repeat(129)),
            role: Role::Student,
            xp: 0,
            streak: 0,
            last_day: 0,
            badges: vec![],
            subject: String::new(),
            school: String::new(),
            check: None,
        };
        assert!(!login_ok(&"a".repeat(129), Some(&u)).await);
        let u = User {
            pass_hash: hash_password("motdepasse"),
            ..u
        };
        assert!(login_ok("motdepasse", Some(&u)).await);
        assert!(!login_ok("motdepasse", None).await);
    }

    #[test]
    fn valid_student() {
        let mut b = body(Role::Student);
        b.subject = "ignorée".into();
        b.school = "ignoré".into();
        let (f, l, e, s, sc) = ok(&b);
        assert_eq!(
            (f.as_str(), l.as_str(), e.as_str()),
            ("Alice", "Martin", "alice@example.com")
        );
        assert_eq!((s.as_str(), sc.as_str()), ("", ""));
    }

    #[test]
    fn valid_teacher() {
        let (_, _, _, s, sc) = ok(&body(Role::Teacher));
        assert_eq!((s.as_str(), sc.as_str()), ("Maths", "Lycée Hugo"));
    }

    #[test]
    fn teacher_school_optional() {
        let mut b = body(Role::Teacher);
        b.school = "   ".into();
        assert_eq!(ok(&b).4, "");
    }

    #[test]
    fn teacher_without_subject() {
        for sub in ["", "   "] {
            let mut b = body(Role::Teacher);
            b.subject = sub.into();
            assert_eq!(err_msg(&b), "Écrivez la matière que vous enseignez.");
        }
    }

    fn pending(late: bool) -> PendingAnswer {
        PendingAnswer {
            copy: "Le travail rend libre selon Zola.".into(),
            question: "Q".into(),
            round: 0,
            secs: 30,
            late,
        }
    }

    #[test]
    fn answer_score_uses_ai_verdict_and_speed() {
        let v = (80, "Retrouve Zola.".to_string());
        assert!((answer_score(Some(&v), "x", &pending(false)) - 0.83).abs() < 1e-4);
        assert!((answer_score(Some(&v), "x", &pending(true)) - 0.68).abs() < 1e-4);
        let weak = (10, "Réponse générale.".to_string());
        assert!(
            answer_score(
                Some(&weak),
                "une réponse très longue et générale",
                &pending(false)
            ) < 0.25
        );
    }

    #[test]
    fn answer_score_falls_back_to_local_score() {
        let local = answer_score(None, "Zola travail libre", &pending(false));
        assert!(
            (local
                - score_answer(
                    "Zola travail libre",
                    "Le travail rend libre selon Zola.",
                    30,
                    DUEL_SECONDS
                ))
            .abs()
                < 1e-6
        );
    }

    #[test]
    fn duel_detail_pairs_questions_answers_and_verdicts() {
        let d = Duel {
            assignment_id: "a".into(),
            student_id: "s".into(),
            questions: vec!["Q1".into(), "Q2".into()],
            answers: vec![DuelAnswer {
                text: "R1".into(),
                secs: 20,
                score: 0.8,
                late: false,
                ai_score: Some(85),
                verdict: Some("Bien".into()),
                presence: None,
            }],
            round_started: None,
            xp: 50,
            restarts: 0,
            fresh: false,
        };
        let v = duel_detail(&d);
        assert_eq!(v.len(), 1);
        assert_eq!(v[0]["question"], "Q1");
        assert_eq!(v[0]["score"], 85);
        assert_eq!(v[0]["verdict"], "Bien");
    }

    #[test]
    fn legacy_duel_answer_loads_without_verdict() {
        let a: DuelAnswer =
            serde_json::from_str(r#"{"text":"R","secs":10,"score":0.5,"late":false}"#).unwrap();
        assert_eq!(a.ai_score, None);
        assert_eq!(a.verdict, None);
    }

    fn duel_at(answers: usize, started: Option<u64>) -> Duel {
        let a = DuelAnswer {
            text: "R".into(),
            secs: 5,
            score: 0.5,
            late: false,
            ai_score: None,
            verdict: None,
            presence: None,
        };
        Duel {
            assignment_id: "a".into(),
            student_id: "s".into(),
            questions: vec!["Q1".into(), "Q2".into()],
            answers: vec![a; answers],
            round_started: started,
            xp: 0,
            restarts: 0,
            fresh: false,
        }
    }

    #[test]
    fn cancel_duel_clears_the_attempt_and_returns_its_xp() {
        let mut d = duel_at(1, Some(90));
        d.xp = 50;
        assert_eq!(cancel_duel(&mut d), Some(50));
        assert!(d.answers.is_empty());
        assert_eq!(
            (d.xp, d.round_started, d.fresh, d.restarts),
            (0, None, true, 1)
        );
        assert_eq!(cancel_duel(&mut d), None, "déjà annulé : rien à faire");
    }

    #[test]
    fn cancel_duel_ignores_unstarted_and_finished_duels() {
        assert_eq!(cancel_duel(&mut duel_at(0, None)), None);
        assert_eq!(cancel_duel(&mut duel_at(2, None)), None);
        assert_eq!(cancel_duel(&mut duel_at(0, Some(5))), Some(0));
    }

    #[test]
    fn round_shown_then_left_counts_as_abandoned_after_grace() {
        assert!(!abandoned(&duel_at(0, None), 100));
        assert!(!abandoned(&duel_at(0, Some(99)), 100));
        assert!(abandoned(&duel_at(0, Some(90)), 100));
        assert!(abandoned(&duel_at(1, Some(90)), 100));
        assert!(!abandoned(&duel_at(2, Some(90)), 100));
    }

    #[test]
    fn restart_keeps_answered_questions_and_draws_new_ones() {
        let mut d = duel_at(1, Some(90));
        restart_round(&mut d, vec!["N1".into(), "N2".into()]);
        assert_eq!(d.questions, vec!["Q1".to_string(), "N2".to_string()]);
        assert_eq!((d.round_started, d.restarts), (None, 1));
        let mut d = duel_at(0, Some(90));
        restart_round(&mut d, vec!["N1".into(), "N2".into()]);
        assert_eq!(d.questions, vec!["N1".to_string(), "N2".to_string()]);
    }

    #[test]
    fn presence_lowers_confidence() {
        let mut d = duel_at(2, None);
        assert_eq!(confidence(Some(&d), None), Some(50));
        for a in &mut d.answers {
            a.presence = Some(Presence {
                hand: Some(0.0),
                facing: Some(0.0),
                hidden_ms: 0,
            });
        }
        assert_eq!(confidence(Some(&d), None), Some(25));
        assert_eq!(
            presence_check(Some(&d), None).note,
            Some("Téléphone posé ou pas face à l'élève")
        );
    }

    #[tokio::test]
    async fn health_returns_the_package_version() {
        let Json(v) = health().await;
        assert_eq!(v["ok"], true);
        assert_eq!(v["version"], env!("CARGO_PKG_VERSION"));
        assert_eq!(VERSION.split('.').count(), 3);
    }

    #[test]
    fn check_len_counts_chars_not_bytes() {
        assert!(check_len("éé", 2, "x").is_ok());
        assert!(check_len("ééé", 2, "x").is_err());
        assert!(check_len("", 0, "x").is_ok());
    }

    #[test]
    fn parse_emails_caps_list() {
        let many: Vec<String> = (0..=MAX_EMAILS).map(|i| format!("e{i}@a.fr")).collect();
        assert!(parse_emails(&many).is_err());
        assert_eq!(
            parse_emails(&many[..MAX_EMAILS]).map(|v| v.len()).ok(),
            Some(MAX_EMAILS)
        );
    }

    #[test]
    fn duel_round_view_without_question_is_conflict() {
        let mut d = Duel {
            assignment_id: "a".into(),
            student_id: "s".into(),
            questions: vec![],
            answers: vec![],
            round_started: None,
            xp: 0,
            restarts: 0,
            fresh: false,
        };
        assert!(duel_round_view(&mut d).is_err());
    }

    #[test]
    fn student_without_subject_ok() {
        let mut b = body(Role::Student);
        b.subject = String::new();
        assert!(validate_register(&b).is_ok());
    }

    #[test]
    fn names_required_and_limited() {
        let mut b = body(Role::Student);
        b.first_name = "  ".into();
        assert_eq!(err_msg(&b), "Écrivez votre prénom.");
        let mut b = body(Role::Student);
        b.last_name = "".into();
        assert_eq!(err_msg(&b), "Écrivez votre nom.");
        let mut b = body(Role::Student);
        b.first_name = "a".repeat(61);
        assert_eq!(err_msg(&b), "Un des champs est trop long.");
        b.first_name = "a".repeat(60);
        assert!(validate_register(&b).is_ok());
        b.last_name = "é".repeat(61);
        assert_eq!(err_msg(&b), "Un des champs est trop long.");
    }

    #[test]
    fn email_limits_and_format() {
        for bad in ["", "pasdarobase", "a@b", "@x.fr", "a@@x.fr", "a b@x.fr"] {
            let mut b = body(Role::Student);
            b.email = bad.into();
            assert_eq!(
                err_msg(&b),
                "Écrivez une adresse email valide.",
                "email {bad:?}"
            );
        }
        let mut b = body(Role::Student);
        b.email = format!("{}@x.fr", "a".repeat(250));
        assert_eq!(err_msg(&b), "Un des champs est trop long.");
        b.email = format!("{}@x.fr", "a".repeat(248)); // 254 exactement
        assert!(validate_register(&b).is_ok());
    }

    #[test]
    fn password_limits() {
        let mut b = body(Role::Student);
        b.password = "1234567".into();
        assert_eq!(
            err_msg(&b),
            "Le mot de passe doit avoir au moins 8 caractères."
        );
        b.password = "".into();
        assert_eq!(
            err_msg(&b),
            "Le mot de passe doit avoir au moins 8 caractères."
        );
        b.password = "é".repeat(8); // compte les caractères, pas les octets
        assert!(validate_register(&b).is_ok());
        b.password = "a".repeat(128);
        assert!(validate_register(&b).is_ok());
        b.password = "a".repeat(129);
        assert_eq!(err_msg(&b), "Le mot de passe est trop long.");
    }

    #[test]
    fn teacher_subject_and_school_limits() {
        let mut b = body(Role::Teacher);
        b.subject = "m".repeat(61);
        assert_eq!(err_msg(&b), "Un des champs est trop long.");
        b.subject = "m".repeat(60);
        assert!(validate_register(&b).is_ok());
        b.school = "s".repeat(121);
        assert_eq!(err_msg(&b), "Un des champs est trop long.");
        b.school = "s".repeat(120);
        assert!(validate_register(&b).is_ok());
    }

    #[test]
    fn register_body_json_defaults() {
        let b: RegisterBody = serde_json::from_str(
            r#"{"first_name":"A","last_name":"B","email":"a@b.fr","password":"12345678","role":"student"}"#,
        ).unwrap();
        assert_eq!((b.subject.as_str(), b.school.as_str()), ("", ""));
        assert!(serde_json::from_str::<RegisterBody>(r#"{"first_name":"A"}"#).is_err());
    }

    #[test]
    fn legacy_user_json_loads() {
        let u: User = serde_json::from_str(
            r#"{"id":"1","name":"Old","email":"o@x.fr","pass_hash":"h","role":"teacher","xp":5,"streak":1,"last_day":2,"badges":[]}"#,
        ).unwrap();
        assert_eq!(u.subject, "Français");
        assert_eq!(u.school, "");
        assert_eq!(u.xp, 5);
    }

    #[test]
    fn user_json_keeps_subject_school() {
        let u: User = serde_json::from_str(
            r#"{"id":"1","name":"N","email":"o@x.fr","pass_hash":"h","role":"teacher","xp":0,"streak":0,"last_day":0,"badges":[],"subject":"SVT","school":"Collège"}"#,
        ).unwrap();
        assert_eq!((u.subject.as_str(), u.school.as_str()), ("SVT", "Collège"));
    }
}
