use std::collections::{HashMap, HashSet};

use axum::extract::{Path, State};
use axum::http::StatusCode;
use axum::routing::{get, post};
use axum::{Json, Router};
use rand::seq::SliceRandom;
use serde::Deserialize;
use serde_json::{json, Value};

use crate::ai::{fallback_hunt, score_answer, strip_punct, HuntPlan};
use crate::auth::{check_password_async, hash_password_async, ApiError, Auth};
use crate::db::*;

type ApiResult = Result<Json<Value>, ApiError>;

pub const DUEL_SECONDS: u32 = 60;
const DUEL_ROUND_XP: u32 = 50;
const HUNT_ERROR_XP: u32 = 20;
const HUNT_BONUS_XP: u32 = 40;
const MAX_NAME: usize = 100;
const MAX_ANSWER: usize = 2_000;
const MAX_PAGE: usize = 20_000;
const MAX_EMAILS: usize = 200;

pub fn router(state: AppState) -> Router {
    Router::new()
        .route("/api/health", get(|| async { Json(json!({ "ok": true })) }))
        .route("/api/auth/register", post(register))
        .route("/api/auth/login", post(login))
        .route("/api/me", get(me))
        .route("/api/classes", get(list_classes).post(create_class))
        .route("/api/classes/{id}/invite", post(invite))
        .route(
            "/api/assignments",
            get(list_assignments).post(create_assignment),
        )
        .route("/api/assignments/{id}/submission", post(submit_copy))
        .route("/api/assignments/{id}/status", get(status))
        .route("/api/assignments/{id}/duel/start", post(duel_start))
        .route("/api/assignments/{id}/duel/answer", post(duel_answer))
        .route("/api/assignments/{id}/hunt/start", post(hunt_start))
        .route("/api/assignments/{id}/reward", get(reward))
        .route("/api/assignments/{id}/tracking", get(tracking))
        .route("/api/hunts/{id}/tap", post(hunt_tap))
        .route("/api/hunts/{id}/fix", post(hunt_fix))
        .route("/api/hunts/{id}/hint", post(hunt_hint))
        .with_state(state)
}

// ---------- vues ----------

fn user_view(u: &User) -> Value {
    json!({
        "id": u.id, "name": u.name, "email": u.email, "role": u.role,
        "xp": u.xp, "level": u.xp / XP_PER_LEVEL + 1, "xp_in_level": u.xp % XP_PER_LEVEL,
        "xp_per_level": XP_PER_LEVEL, "streak": u.streak, "badges": u.badges,
    })
}

fn valid_email(e: &str) -> bool {
    let mut p = e.split('@');
    matches!((p.next(), p.next(), p.next()), (Some(a), Some(b), None) if !a.is_empty() && b.contains('.') && !e.contains(' '))
}

/// Refuse (400) un texte de plus de `max` caractères.
fn check_len(text: &str, max: usize, what: &str) -> Result<(), ApiError> {
    if text.chars().count() > max {
        return Err(ApiError::bad(&format!(
            "{what} : {max} caractères maximum."
        )));
    }
    Ok(())
}

fn parse_emails(list: &[String]) -> Result<Vec<String>, ApiError> {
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

fn save(st: &AppState, db: &Db) {
    db.save(&st.path);
}

// ---------- auth ----------

#[derive(Deserialize)]
struct RegisterBody {
    name: String,
    email: String,
    password: String,
    role: Role,
}

async fn register(State(st): State<AppState>, Json(b): Json<RegisterBody>) -> ApiResult {
    let email = b.email.trim().to_lowercase();
    if b.name.trim().is_empty() {
        return Err(ApiError::bad("Écris ton nom."));
    }
    check_len(b.name.trim(), MAX_NAME, "Nom")?;
    if !valid_email(&email) {
        return Err(ApiError::bad("Adresse email non valide."));
    }
    if b.password.chars().count() < 6 {
        return Err(ApiError::bad(
            "Le mot de passe doit faire au moins 6 caractères.",
        ));
    }
    let hash = hash_password_async(b.password.clone()).await;
    let mut db = st.db.lock().unwrap();
    if db.user_by_email(&email).is_some() {
        return Err(ApiError::conflict(
            "Un compte existe déjà avec cette adresse.",
        ));
    }
    let user = User {
        id: new_id(),
        name: b.name.trim().to_string(),
        email,
        pass_hash: hash,
        role: b.role,
        xp: 0,
        streak: 0,
        last_day: 0,
        badges: vec![],
    };
    let token = new_id();
    db.sessions.insert(token.clone(), user.id.clone());
    let view = user_view(&user);
    db.users.insert(user.id.clone(), user);
    save(&st, &db);
    Ok(Json(json!({ "token": token, "user": view })))
}

#[derive(Deserialize)]
struct LoginBody {
    email: String,
    password: String,
}

async fn login(State(st): State<AppState>, Json(b): Json<LoginBody>) -> ApiResult {
    let email = b.email.trim().to_lowercase();
    let user = { st.db.lock().unwrap().user_by_email(&email).cloned() };
    let ok = match &user {
        Some(u) => check_password_async(b.password.clone(), u.pass_hash.clone()).await,
        None => false,
    };
    if !ok {
        return Err(ApiError(
            StatusCode::UNAUTHORIZED,
            "Email ou mot de passe incorrect.".into(),
        ));
    }
    let user = user.unwrap();
    let token = new_id();
    let mut db = st.db.lock().unwrap();
    db.sessions.insert(token.clone(), user.id.clone());
    save(&st, &db);
    Ok(Json(json!({ "token": token, "user": user_view(&user) })))
}

async fn me(auth: Auth) -> ApiResult {
    Ok(Json(user_view(&auth.0)))
}

// ---------- classes ----------

fn class_view(db: &Db, c: &Class) -> Value {
    let students: Vec<Value> = c
        .emails
        .iter()
        .map(|e| {
            let u = db.user_by_email(e);
            json!({ "email": e, "name": u.map(|u| u.name.clone()), "joined": u.is_some() })
        })
        .collect();
    json!({ "id": c.id, "name": c.name, "students": students })
}

/// Vue d'une classe pour un élève : sans la liste (ni emails) des camarades.
fn student_class_view(c: &Class) -> Value {
    json!({ "id": c.id, "name": c.name, "students": [] })
}

async fn list_classes(State(st): State<AppState>, auth: Auth) -> ApiResult {
    let u = auth.0;
    let db = st.db.lock().unwrap();
    let teacher = u.role == Role::Teacher;
    let list: Vec<Value> = db
        .classes
        .iter()
        .filter(|c| {
            if teacher {
                c.teacher_id == u.id
            } else {
                c.emails.contains(&u.email)
            }
        })
        .map(|c| {
            if teacher {
                class_view(&db, c)
            } else {
                student_class_view(c)
            }
        })
        .collect();
    Ok(Json(json!(list)))
}

#[derive(Deserialize)]
struct ClassBody {
    name: String,
    #[serde(default)]
    emails: Vec<String>,
}

async fn create_class(
    State(st): State<AppState>,
    auth: Auth,
    Json(b): Json<ClassBody>,
) -> ApiResult {
    let u = auth.require(Role::Teacher)?;
    if b.name.trim().is_empty() {
        return Err(ApiError::bad("Donne un nom à la classe avant de la créer."));
    }
    check_len(b.name.trim(), MAX_NAME, "Nom de classe")?;
    let emails = parse_emails(&b.emails)?;
    let class = Class {
        id: new_id(),
        name: b.name.trim().to_string(),
        teacher_id: u.id,
        emails,
    };
    let mut db = st.db.lock().unwrap();
    let v = class_view(&db, &class);
    db.classes.push(class);
    save(&st, &db);
    Ok(Json(v))
}

#[derive(Deserialize)]
struct InviteBody {
    emails: Vec<String>,
}

async fn invite(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
    Json(b): Json<InviteBody>,
) -> ApiResult {
    let u = auth.require(Role::Teacher)?;
    let emails = parse_emails(&b.emails)?;
    let mut db = st.db.lock().unwrap();
    let pos = db
        .classes
        .iter()
        .position(|c| c.id == id && c.teacher_id == u.id)
        .ok_or_else(|| ApiError::not_found("Classe introuvable"))?;
    for e in emails {
        if !db.classes[pos].emails.contains(&e) {
            db.classes[pos].emails.push(e);
        }
    }
    let v = class_view(&db, &db.classes[pos]);
    save(&st, &db);
    Ok(Json(v))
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
        v["hunt_done"] = json!(db.hunt_for(&a.id, &s.id).map(|h| h.won).unwrap_or(false));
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

fn student_assignment(db: &Db, u: &User, id: &str) -> Result<Assignment, ApiError> {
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
    let (title, text, exists) = {
        let db = st.db.lock().unwrap();
        let a = student_assignment(&db, &u, &id)?;
        if !a.duel {
            return Err(ApiError::bad("Ce devoir n'a pas de duel."));
        }
        let sub = db
            .submission(&id, &u.id)
            .ok_or_else(|| ApiError::conflict("Envoie d'abord ta copie."))?;
        (a.title, sub.text.clone(), db.duel(&id, &u.id).is_some())
    };
    let questions = if exists {
        None
    } else {
        Some(st.ai.duel_questions(&title, &text).await)
    };
    // Création et lecture sous un seul verrou : une copie renvoyée entre-temps ne peut rien casser.
    let mut db = st.db.lock().unwrap();
    if let Some(questions) = questions.filter(|_| db.duel(&id, &u.id).is_none()) {
        db.duels.push(Duel {
            assignment_id: id.clone(),
            student_id: u.id.clone(),
            questions,
            answers: vec![],
            round_started: None,
            xp: 0,
        });
    }
    let d = db
        .duels
        .iter_mut()
        .find(|d| d.assignment_id == id && d.student_id == u.id)
        .ok_or_else(|| ApiError::conflict("Relance le duel."))?;
    let v = duel_round_view(d)?;
    save(&st, &db);
    Ok(Json(v))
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
    let mut db = st.db.lock().unwrap();
    let copy = db
        .submission(&id, &u.id)
        .map(|s| s.text.clone())
        .ok_or_else(|| ApiError::conflict("Envoie d'abord ta copie."))?;
    let d = db
        .duels
        .iter_mut()
        .find(|d| d.assignment_id == id && d.student_id == u.id)
        .ok_or_else(|| ApiError::conflict("Lance d'abord le duel."))?;
    let started = d
        .round_started
        .ok_or_else(|| ApiError::conflict("Lance d'abord la manche."))?;
    if d.answers.len() >= 2 {
        return Err(ApiError::conflict("Duel déjà terminé."));
    }
    let secs = now().saturating_sub(started) as u32;
    let late = secs > DUEL_SECONDS + 3;
    let score = score_answer(&answer, &copy, secs, DUEL_SECONDS);
    d.answers.push(DuelAnswer {
        text: answer,
        secs,
        score,
        late,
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
        json!({ "done": done, "gained": DUEL_ROUND_XP, "xp": total, "late": late }),
    ))
}

// ---------- chasse à l'erreur ----------

fn hunt_view(h: &Hunt) -> Value {
    let words: Vec<Value> = h
        .words
        .iter()
        .enumerate()
        .map(|(i, w)| match h.faults.get(&i) {
            Some(f) if h.fixed.contains(&i) => {
                json!({ "text": format!("{}{}", f.right, f.suffix), "fixed": true })
            }
            _ => json!({ "text": w, "fixed": false }),
        })
        .collect();
    json!({
        "id": h.id, "words": words, "lives": h.lives, "found": h.fixed.len(), "total": h.faults.len(),
        "finished": h.finished, "won": h.won, "xp": h.xp + h.bonus,
    })
}

fn build_hunt(plan: HuntPlan) -> Option<(Vec<String>, HashMap<usize, Fault>)> {
    let mut words: Vec<String> = plan.passage.split_whitespace().map(String::from).collect();
    let mut faults: HashMap<usize, Fault> = HashMap::new();
    for c in plan.corruptions {
        let idx = words.iter().enumerate().position(|(i, w)| {
            !faults.contains_key(&i) && strip_punct(w).0.to_lowercase() == c.word.to_lowercase()
        })?;
        let (core, suffix) = strip_punct(&words[idx]);
        let (right, suffix) = (core.to_string(), suffix.to_string());
        if c.wrong.is_empty() || c.wrong == right {
            return None;
        }
        let mut options = c.options.clone();
        if !options.contains(&right) {
            options.push(right.clone());
        }
        options.truncate(4);
        if !options.contains(&right) {
            options[0] = right.clone();
        }
        options.shuffle(&mut rand::rng());
        words[idx] = format!("{}{}", c.wrong, suffix);
        faults.insert(
            idx,
            Fault {
                right,
                wrong: c.wrong,
                suffix,
                options,
                rule: c.rule,
            },
        );
    }
    (faults.len() == 3).then_some((words, faults))
}

async fn hunt_start(State(st): State<AppState>, auth: Auth, Path(id): Path<String>) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let text = {
        let db = st.db.lock().unwrap();
        let a = student_assignment(&db, &u, &id)?;
        if !a.hunt {
            return Err(ApiError::bad("Ce devoir n'a pas de chasse à l'erreur."));
        }
        if let Some(h) = db.hunt_for(&id, &u.id) {
            // Une chasse perdue peut être rejouée avec un nouvel extrait ; sinon on reprend.
            if !(h.finished && !h.won) {
                return Ok(Json(hunt_view(h)));
            }
        }
        db.submission(&id, &u.id)
            .map(|s| s.text.clone())
            .ok_or_else(|| ApiError::conflict("Envoie d'abord ta copie."))?
    };
    let plan = st.ai.hunt_plan(&text).await;
    let (words, faults) = match build_hunt(plan) {
        Some(x) => x,
        None => build_hunt(fallback_hunt(&text)).ok_or_else(|| {
            ApiError(
                StatusCode::UNPROCESSABLE_ENTITY,
                "Ta copie est trop courte pour la chasse.".into(),
            )
        })?,
    };
    let mut db = st.db.lock().unwrap();
    db.hunts
        .retain(|_, h| !(h.assignment_id == id && h.student_id == u.id));
    let h = Hunt {
        id: new_id(),
        assignment_id: id,
        student_id: u.id,
        words,
        faults,
        fixed: HashSet::new(),
        lives: 3,
        xp: 0,
        bonus: 0,
        finished: false,
        won: false,
        missed_rules: vec![],
    };
    let v = hunt_view(&h);
    db.hunts.insert(h.id.clone(), h);
    save(&st, &db);
    Ok(Json(v))
}

#[derive(Deserialize)]
struct TapBody {
    index: usize,
}

#[derive(Deserialize)]
struct FixBody {
    index: usize,
    choice: String,
}

/// Chasse en cours de l'élève, ou 404 / 409.
fn active_hunt<'a>(db: &'a mut Db, id: &str, uid: &str) -> Result<&'a mut Hunt, ApiError> {
    let h = db
        .hunts
        .get_mut(id)
        .filter(|h| h.student_id == uid)
        .ok_or_else(|| ApiError::not_found("Chasse introuvable"))?;
    if h.finished {
        return Err(ApiError::conflict("La chasse est terminée."));
    }
    Ok(h)
}

/// Vérifie qu'un index désigne un mot pas encore corrigé.
fn check_index(h: &Hunt, index: usize) -> Result<(), ApiError> {
    if index >= h.words.len() || h.fixed.contains(&index) {
        return Err(ApiError::bad("Mot invalide."));
    }
    Ok(())
}

/// Mot correct désigné comme erreur : coûte une vie (même règle pour /tap et /fix).
fn miss_view(h: &mut Hunt, index: usize) -> Value {
    let word = strip_punct(&h.words[index]).0.to_string();
    lose_life(h);
    json!({ "fault": false, "message": format!("« {word} » est correct. Cherche encore !"), "hunt": hunt_view(h) })
}

fn lose_life(h: &mut Hunt) {
    h.lives = h.lives.saturating_sub(1);
    if h.lives == 0 {
        h.finished = true;
    }
}

async fn hunt_tap(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
    Json(b): Json<TapBody>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let mut db = st.db.lock().unwrap();
    let h = active_hunt(&mut db, &id, &u.id)?;
    check_index(h, b.index)?;
    let v = match h.faults.get(&b.index) {
        Some(f) => {
            json!({ "fault": true, "options": f.options, "word": strip_punct(&h.words[b.index]).0, "hunt": hunt_view(h) })
        }
        None => miss_view(h, b.index),
    };
    save(&st, &db);
    Ok(Json(v))
}

async fn hunt_fix(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
    Json(b): Json<FixBody>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let mut db = st.db.lock().unwrap();
    let h = active_hunt(&mut db, &id, &u.id)?;
    check_index(h, b.index)?;
    let Some(f) = h.faults.get(&b.index).cloned() else {
        // Même sanction qu'un mauvais /tap : pas de sondage gratuit des erreurs.
        let mut v = miss_view(h, b.index);
        v["correct"] = json!(false);
        save(&st, &db);
        return Ok(Json(v));
    };
    let (correct, gain, message) = apply_fix(h, b.index, &f, &b.choice);
    let view = hunt_view(h);
    let won = h.won;
    db.add_xp(&u.id, gain);
    if won {
        db.give_badge(&u.id, "Œil de lynx");
    }
    save(&st, &db);
    Ok(Json(
        json!({ "correct": correct, "message": message, "hunt": view }),
    ))
}

/// Applique une correction proposée : (juste ?, XP gagné, message).
fn apply_fix(h: &mut Hunt, index: usize, f: &Fault, choice: &str) -> (bool, u32, String) {
    if choice != f.right {
        h.missed_rules.push(f.rule.clone());
        lose_life(h);
        return (false, 0, "Pas encore. Essaie une autre forme.".to_string());
    }
    h.fixed.insert(index);
    h.xp += HUNT_ERROR_XP;
    if h.fixed.len() < h.faults.len() {
        return (true, HUNT_ERROR_XP, format!("Bien vu ! {}", f.rule));
    }
    h.finished = true;
    h.won = true;
    if h.lives < 3 {
        return (
            true,
            HUNT_ERROR_XP,
            format!("Bien vu ! {} Chasse réussie !", f.rule),
        );
    }
    h.bonus = HUNT_BONUS_XP;
    (
        true,
        HUNT_ERROR_XP + HUNT_BONUS_XP,
        format!("Bien vu ! {} Sans faute : bonus de 40 XP !", f.rule),
    )
}

async fn hunt_hint(State(st): State<AppState>, auth: Auth, Path(id): Path<String>) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let mut db = st.db.lock().unwrap();
    let h = active_hunt(&mut db, &id, &u.id)?;
    let mut idx: Vec<usize> = h
        .faults
        .keys()
        .copied()
        .filter(|i| !h.fixed.contains(i))
        .collect();
    idx.sort();
    let i = idx[0];
    let near = if i > 0 {
        strip_punct(&h.words[i - 1]).0.to_string()
    } else {
        strip_punct(&h.words[i]).0.to_string()
    };
    lose_life(h);
    let message = if i > 0 {
        format!("Indice : regarde le mot juste après « {near} ».")
    } else {
        "Indice : regarde le tout premier mot.".to_string()
    };
    let v = json!({ "message": message, "hunt": hunt_view(h) });
    save(&st, &db);
    Ok(Json(v))
}

// ---------- coffre ----------

async fn reward(State(st): State<AppState>, auth: Auth, Path(id): Path<String>) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let db = st.db.lock().unwrap();
    let a = student_assignment(&db, &u, &id)?;
    let duel = db.duel(&id, &u.id);
    let hunt = db.hunt_for(&id, &u.id);
    let duel_done = !a.duel || duel.map(|d| d.answers.len() >= 2).unwrap_or(false);
    let hunt_done = !a.hunt || hunt.map(|h| h.won).unwrap_or(false);
    let duel_xp = duel.map(|d| d.xp).unwrap_or(0);
    let hunt_xp = hunt.map(|h| h.xp).unwrap_or(0);
    let bonus = hunt.map(|h| h.bonus).unwrap_or(0);
    let user = db.users.get(&u.id).unwrap();
    Ok(Json(json!({
        "ready": duel_done && hunt_done, "duel_xp": duel_xp, "hunt_xp": hunt_xp, "bonus": bonus,
        "total": duel_xp + hunt_xp + bonus, "user": user_view(user),
    })))
}

// ---------- suivi professeur ----------

fn confidence(duel: Option<&Duel>, hunt: Option<&Hunt>) -> Option<u32> {
    // Il faut avoir joué le duel pour avoir une estimation ; la chasse l'affine.
    let d = duel.filter(|d| d.answers.len() >= 2)?;
    let duel_score = d.answers.iter().map(|a| a.score).sum::<f32>() / d.answers.len() as f32;
    let score = match hunt.filter(|h| h.finished) {
        Some(h) => {
            let hs = 0.6 * (h.fixed.len() as f32 / 3.0) + 0.4 * (h.lives as f32 / 3.0);
            0.6 * duel_score + 0.4 * hs
        }
        None => duel_score,
    };
    Some((score.clamp(0.0, 1.0) * 100.0).round() as u32)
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
    let mut rules: HashMap<String, u32> = HashMap::new();
    let mut confs: Vec<u32> = vec![];
    let mut rows = vec![];
    for email in &class.emails {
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
        if sub.is_some() {
            copies += 1;
        }
        let duel_ok = duel.map(|d| d.answers.len() >= 2).unwrap_or(false);
        if duel_ok {
            duels_done += 1;
        }
        if hunt.map(|h| h.won).unwrap_or(false) {
            hunts_done += 1;
        }
        if let Some(h) = hunt {
            for r in &h.missed_rules {
                *rules.entry(r.clone()).or_default() += 1;
            }
        }
        let conf = confidence(duel, hunt);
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
        } else if hunt.map(|h| h.lives < 3).unwrap_or(false) {
            "Erreurs à revoir"
        } else {
            "—"
        };
        rows.push(json!({
            "name": name, "email": email,
            "copy": sub.map(|s| format!("Reçue · {} page{}", s.pages.len(), if s.pages.len() > 1 { "s" } else { "" })).unwrap_or_else(|| "En attente".into()),
            "replies": duel.map(|d| format!("{} / 2", d.answers.len())).unwrap_or_else(|| "—".into()),
            "errors": hunt.map(|h| format!("{} / 3", h.fixed.len())).unwrap_or_else(|| "—".into()),
            "confidence": conf, "note": note,
        }));
    }
    let mut blocks: Vec<(String, u32)> = rules.into_iter().collect();
    blocks.sort_by_key(|b| std::cmp::Reverse(b.1));
    let blocks: Vec<String> = blocks.into_iter().take(3).map(|(r, _)| r).collect();
    let avg = if confs.is_empty() {
        None
    } else {
        Some(confs.iter().sum::<u32>() / confs.len() as u32)
    };
    Ok(Json(json!({
        "assignment": assignment_view(&db, a, None),
        "stats": {
            "copies": copies, "students": class.emails.len(), "duels_done": duels_done,
            "hunts_done": hunts_done, "avg_confidence": avg, "evaluated": confs.len(),
        },
        "blocks": blocks, "students": rows,
    })))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn hunt() -> Hunt {
        let fault = Fault {
            right: "chat".into(),
            wrong: "chats".into(),
            suffix: String::new(),
            options: vec![],
            rule: "accord".into(),
        };
        Hunt {
            id: "h".into(),
            assignment_id: "a".into(),
            student_id: "s".into(),
            words: vec!["le".into(), "chats".into(), "dort.".into()],
            faults: HashMap::from([(1, fault)]),
            fixed: HashSet::new(),
            lives: 3,
            xp: 0,
            bonus: 0,
            finished: false,
            won: false,
            missed_rules: vec![],
        }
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
    fn miss_costs_a_life() {
        let mut h = hunt();
        let v = miss_view(&mut h, 0);
        assert_eq!(h.lives, 2);
        assert_eq!(v["fault"], json!(false));
    }

    #[test]
    fn check_index_rejects_out_of_range_and_fixed() {
        let mut h = hunt();
        assert!(check_index(&h, 3).is_err());
        h.fixed.insert(1);
        assert!(check_index(&h, 1).is_err());
        assert!(check_index(&h, 0).is_ok());
    }

    #[test]
    fn apply_fix_right_and_wrong() {
        let mut h = hunt();
        let f = h.faults[&1].clone();
        assert!(!apply_fix(&mut h, 1, &f, "chien").0);
        assert_eq!(h.lives, 2);
        let (ok, gain, _) = apply_fix(&mut h, 1, &f, "chat");
        assert!(ok && h.won && gain == HUNT_ERROR_XP);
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
        };
        assert!(duel_round_view(&mut d).is_err());
    }
}
