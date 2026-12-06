//! Classes et appartenance des élèves.
//!
//! Un élève entre dans une classe sur invitation du professeur, qu'il accepte dans l'app.
//! Il n'est que dans une classe par matière : accepter une autre classe de la même matière
//! le fait quitter l'ancienne (changement de classe, visible des deux professeurs).
//! Seul le professeur peut retirer un élève. Rien n'est effacé : chaque passage est gardé.

use axum::extract::{Path, State};
use axum::Json;
use serde::Deserialize;
use serde_json::{json, Value};

use crate::auth::{ApiError, Auth};
use crate::db::*;
use crate::mail::{class_invitation, Mail, Mailer};
use crate::routes::{check_len, parse_emails, save, ApiResult, MAX_NAME};

/// Élèves invités ou inscrits au plus dans une classe.
pub const MAX_CLASS_SIZE: usize = 200;
/// Passages gardés au plus dans une classe (historique compris).
const MAX_STINTS: usize = 5 * MAX_CLASS_SIZE;
/// Refus après lesquels le professeur ne peut plus réinviter l'élève.
const MAX_DECLINES: usize = 2;

/// # Même matière ? (sans tenir compte des majuscules ni des espaces autour)
fn same_subject(a: &str, b: &str) -> bool {
    a.trim().to_lowercase() == b.trim().to_lowercase()
}

/// # Invité ou inscrit : l'élève compte dans la classe
fn is_open(s: MemberStatus) -> bool {
    matches!(s, MemberStatus::Invited | MemberStatus::Active)
}

/// # Nombre de refus d'un élève pour cette classe
fn declines(c: &Class, email: &str) -> usize {
    c.members
        .iter()
        .filter(|m| m.email == email && m.status == MemberStatus::Declined)
        .count()
}

/// # Invite des adresses dans une classe
///
/// Les élèves déjà invités ou inscrits sont ignorés ; un élève parti, retiré ou qui
/// avait refusé reçoit une nouvelle invitation (nouveau passage, l'ancien reste).
/// Après [`MAX_DECLINES`] refus, l'élève n'est plus réinvité (pas d'invitations en boucle).
///
/// ## Returns
/// Les adresses nouvellement invitées.
///
/// ## Raises
/// `400` si la classe dépasserait [`MAX_CLASS_SIZE`] élèves ou [`MAX_STINTS`] passages,
/// ou si l'élève a déjà refusé [`MAX_DECLINES`] fois.
pub fn invite_emails(c: &mut Class, emails: &[String], at: u64) -> Result<Vec<String>, ApiError> {
    let mut new: Vec<&String> = vec![];
    for e in emails {
        if !new.contains(&e) && !c.status_of(e).is_some_and(is_open) {
            new.push(e);
        }
    }
    if let Some(e) = new.iter().find(|e| declines(c, e) >= MAX_DECLINES) {
        return Err(ApiError::bad(&format!(
            "{e} a déjà refusé l'invitation {MAX_DECLINES} fois : il ne peut plus être réinvité."
        )));
    }
    if c.members.len() + new.len() > MAX_STINTS {
        return Err(ApiError::bad(
            "Historique de la classe complet : créez une nouvelle classe.",
        ));
    }
    let open = c.latest().iter().filter(|m| is_open(m.status)).count();
    if open + new.len() > MAX_CLASS_SIZE {
        return Err(ApiError::bad(&format!(
            "Une classe compte {MAX_CLASS_SIZE} élèves au plus."
        )));
    }
    for e in &new {
        c.members.push(Member::invited(e, at));
    }
    Ok(new.into_iter().cloned().collect())
}

/// Délai avant de renvoyer un email d'invitation à la même adresse pour la même classe.
const MAIL_COOLDOWN_SECS: u64 = 86_400;

/// # Un email d'invitation est-il déjà parti récemment ? (passages précédents de l'adresse)
///
/// Évite qu'inviter, annuler et réinviter en boucle serve à inonder une boîte mail.
fn recently_emailed(c: &Class, email: &str, at: u64) -> bool {
    c.members
        .iter()
        .rev()
        .filter(|m| m.email == email)
        .skip(1)
        .any(|m| at.saturating_sub(m.invited_at) < MAIL_COOLDOWN_SECS)
}

/// # Prépare les emails d'invitation (à envoyer une fois le verrou relâché)
fn invitation_mails(
    db: &Db,
    c: &Class,
    emails: &[String],
    at: u64,
    mailer: &Mailer,
) -> Vec<(String, Mail)> {
    let teacher = db
        .users
        .get(&c.teacher_id)
        .map(|t| t.name.as_str())
        .unwrap_or("Ton professeur");
    let fresh: Vec<&String> = emails
        .iter()
        .filter(|e| !recently_emailed(c, e, at))
        .collect();
    let allowed = mailer.reserve(&c.teacher_id, fresh.len(), at / 86_400);
    if allowed < fresh.len() {
        eprintln!(
            "Quota d'emails atteint pour un professeur : {} invitation(s) sans email.",
            fresh.len() - allowed
        );
    }
    fresh
        .into_iter()
        .take(allowed)
        .map(|e| {
            let has_account = db.user_by_email(e).is_some();
            (
                e.clone(),
                class_invitation(mailer, teacher, &c.name, &c.subject, has_account),
            )
        })
        .collect()
}

/// # Envoie les emails préparés
fn send_all(st: &AppState, mails: Vec<(String, Mail)>) {
    for (to, mail) in mails {
        st.mail.send(&to, mail);
    }
}

/// # L'élève accepte une invitation
///
/// Il quitte la classe de la même matière où il était (départ noté vers la nouvelle).
///
/// ## Returns
/// L'identifiant de la classe quittée, s'il y en a une.
///
/// ## Raises
/// `404` s'il n'y a pas d'invitation en attente pour cet élève dans cette classe.
pub fn accept(
    db: &mut Db,
    class_id: &str,
    email: &str,
    at: u64,
) -> Result<Option<String>, ApiError> {
    let pos = invitation(db, class_id, email)?;
    let subject = db.classes[pos].subject.clone();
    let mut left = None;
    for c in db.classes.iter_mut() {
        if c.id == class_id || !same_subject(&c.subject, &subject) {
            continue;
        }
        if let Some(m) = c
            .current_mut(email)
            .filter(|m| m.status == MemberStatus::Active)
        {
            m.status = MemberStatus::Left;
            m.left_at = Some(at);
            m.to_class = Some(class_id.to_string());
            left = Some(c.id.clone());
        }
    }
    if let Some(m) = db.classes[pos].current_mut(email) {
        m.status = MemberStatus::Active;
        m.joined_at = Some(at);
        m.from_class = left.clone();
    }
    Ok(left)
}

/// # L'élève refuse une invitation
///
/// ## Raises
/// `404` s'il n'y a pas d'invitation en attente.
pub fn decline(db: &mut Db, class_id: &str, email: &str, at: u64) -> Result<(), ApiError> {
    let pos = invitation(db, class_id, email)?;
    if let Some(m) = db.classes[pos].current_mut(email) {
        m.status = MemberStatus::Declined;
        m.left_at = Some(at);
    }
    Ok(())
}

/// # Position de la classe où l'élève a une invitation en attente
fn invitation(db: &Db, class_id: &str, email: &str) -> Result<usize, ApiError> {
    db.classes
        .iter()
        .position(|c| c.id == class_id && c.status_of(email) == Some(MemberStatus::Invited))
        .ok_or_else(|| ApiError::not_found("Invitation introuvable ou déjà traitée."))
}

/// # Le professeur retire un élève (ou annule son invitation)
///
/// ## Raises
/// `404` si l'élève n'est ni invité ni inscrit.
pub fn remove(c: &mut Class, email: &str, at: u64) -> Result<(), ApiError> {
    let m = c
        .current_mut(email)
        .filter(|m| is_open(m.status))
        .ok_or_else(|| ApiError::not_found("Cet élève n'est pas dans la classe."))?;
    m.status = MemberStatus::Left;
    m.left_at = Some(at);
    m.removed = true;
    Ok(())
}

// ---------- vues ----------

fn class_name(db: &Db, id: &Option<String>) -> Option<String> {
    let id = id.as_ref()?;
    db.classes
        .iter()
        .find(|c| &c.id == id)
        .map(|c| c.name.clone())
}

/// Le nom de l'élève n'est montré qu'une fois l'invitation acceptée (au moins une fois) :
/// inviter une adresse ne révèle ni si elle a un compte, ni le nom de son titulaire.
fn member_view(db: &Db, m: &Member) -> Value {
    let u = m.joined_at.and(db.user_by_email(&m.email));
    json!({
        "email": m.email, "name": u.map(|u| u.name.clone()), "account": u.is_some(),
        "status": m.status, "invited_at": m.invited_at, "joined_at": m.joined_at,
        "left_at": m.left_at, "removed": m.removed,
        "from_class": class_name(db, &m.from_class), "to_class": class_name(db, &m.to_class),
    })
}

/// # Vue d'une classe pour son professeur : chaque élève avec son état actuel
pub fn class_view(db: &Db, c: &Class) -> Value {
    let students: Vec<Value> = c.latest().into_iter().map(|m| member_view(db, m)).collect();
    json!({ "id": c.id, "name": c.name, "subject": c.subject, "students": students })
}

/// # Vue d'une classe pour un élève : sans la liste (ni emails) des camarades
fn student_class_view(db: &Db, c: &Class) -> Value {
    let teacher = db.users.get(&c.teacher_id).map(|t| t.name.clone());
    json!({ "id": c.id, "name": c.name, "subject": c.subject, "teacher_name": teacher, "students": [] })
}

// ---------- routes ----------

pub async fn list_classes(State(st): State<AppState>, auth: Auth) -> ApiResult {
    let u = auth.0;
    let db = st.db.lock().unwrap();
    let list: Vec<Value> = if u.role == Role::Teacher {
        db.classes
            .iter()
            .filter(|c| c.teacher_id == u.id)
            .map(|c| class_view(&db, c))
            .collect()
    } else {
        db.classes
            .iter()
            .filter(|c| c.status_of(&u.email) == Some(MemberStatus::Active))
            .map(|c| student_class_view(&db, c))
            .collect()
    };
    Ok(Json(json!(list)))
}

#[derive(Deserialize)]
pub struct ClassBody {
    name: String,
    #[serde(default)]
    emails: Vec<String>,
}

pub async fn create_class(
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
    let mut class = Class {
        id: new_id(),
        name: b.name.trim().to_string(),
        teacher_id: u.id,
        subject: u.subject,
        members: vec![],
        emails: vec![],
    };
    let at = now();
    let invited = invite_emails(&mut class, &emails, at)?;
    let mut db = st.db.lock().unwrap();
    let v = class_view(&db, &class);
    let mails = invitation_mails(&db, &class, &invited, at, &st.mail);
    db.classes.push(class);
    save(&st, &db);
    drop(db);
    send_all(&st, mails);
    Ok(Json(v))
}

#[derive(Deserialize)]
pub struct InviteBody {
    emails: Vec<String>,
}

/// # Position d'une classe du professeur connecté
fn own_class(db: &Db, u: &User, id: &str) -> Result<usize, ApiError> {
    db.classes
        .iter()
        .position(|c| c.id == id && c.teacher_id == u.id)
        .ok_or_else(|| ApiError::not_found("Classe introuvable"))
}

pub async fn invite(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
    Json(b): Json<InviteBody>,
) -> ApiResult {
    let u = auth.require(Role::Teacher)?;
    let emails = parse_emails(&b.emails)?;
    let mut db = st.db.lock().unwrap();
    let pos = own_class(&db, &u, &id)?;
    let at = now();
    let invited = invite_emails(&mut db.classes[pos], &emails, at)?;
    let v = class_view(&db, &db.classes[pos]);
    let mails = invitation_mails(&db, &db.classes[pos], &invited, at, &st.mail);
    save(&st, &db);
    drop(db);
    send_all(&st, mails);
    Ok(Json(v))
}

#[derive(Deserialize)]
pub struct RemoveBody {
    email: String,
}

pub async fn remove_student(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
    Json(b): Json<RemoveBody>,
) -> ApiResult {
    let u = auth.require(Role::Teacher)?;
    let email = b.email.trim().to_lowercase();
    let mut db = st.db.lock().unwrap();
    let pos = own_class(&db, &u, &id)?;
    remove(&mut db.classes[pos], &email, now())?;
    let v = class_view(&db, &db.classes[pos]);
    save(&st, &db);
    Ok(Json(v))
}

/// Invitations en attente de l'élève, avec la classe de même matière qu'il quitterait.
pub async fn invitations(State(st): State<AppState>, auth: Auth) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let db = st.db.lock().unwrap();
    let list: Vec<Value> = db
        .classes
        .iter()
        .filter(|c| c.status_of(&u.email) == Some(MemberStatus::Invited))
        .map(|c| {
            let replaces = db
                .classes
                .iter()
                .find(|o| {
                    o.id != c.id
                        && same_subject(&o.subject, &c.subject)
                        && o.status_of(&u.email) == Some(MemberStatus::Active)
                })
                .map(|o| o.name.clone());
            let mut v = student_class_view(&db, c);
            v["replaces"] = json!(replaces);
            v
        })
        .collect();
    Ok(Json(json!(list)))
}

pub async fn accept_invitation(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let mut db = st.db.lock().unwrap();
    let left = accept(&mut db, &id, &u.email, now())?;
    let class = db
        .classes
        .iter()
        .find(|c| c.id == id)
        .map(|c| student_class_view(&db, c));
    let left = class_name(&db, &left);
    save(&st, &db);
    Ok(Json(json!({ "class": class, "left": left })))
}

pub async fn decline_invitation(
    State(st): State<AppState>,
    auth: Auth,
    Path(id): Path<String>,
) -> ApiResult {
    let u = auth.require(Role::Student)?;
    let mut db = st.db.lock().unwrap();
    decline(&mut db, &id, &u.email, now())?;
    save(&st, &db);
    Ok(Json(json!({ "ok": true })))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn class(id: &str, subject: &str) -> Class {
        Class {
            id: id.into(),
            name: format!("Classe {id}"),
            teacher_id: "t".into(),
            subject: subject.into(),
            members: vec![],
            emails: vec![],
        }
    }

    fn db_with(classes: Vec<Class>) -> Db {
        Db {
            classes,
            ..Db::default()
        }
    }

    const LEA: &str = "lea@ripo.app";

    #[test]
    fn invited_student_is_not_member_until_accepting() {
        let mut c = class("a", "Français");
        invite_emails(&mut c, &[LEA.into()], 1).unwrap();
        let mut db = db_with(vec![c]);
        assert!(!db.is_member("a", LEA));
        assert_eq!(accept(&mut db, "a", LEA, 2).unwrap(), None);
        assert!(db.is_member("a", LEA));
        assert_eq!(db.classes[0].current(LEA).unwrap().joined_at, Some(2));
    }

    #[test]
    fn accepting_same_subject_leaves_old_class() {
        let mut old = class("old", "Français");
        old.members.push(Member::active(LEA, Some(1)));
        let mut new = class("new", " français ");
        invite_emails(&mut new, &[LEA.into()], 5).unwrap();
        let mut db = db_with(vec![old, new]);
        assert_eq!(accept(&mut db, "new", LEA, 9).unwrap(), Some("old".into()));
        assert!(!db.is_member("old", LEA));
        assert!(db.is_member("new", LEA));
        let gone = db.classes[0].current(LEA).unwrap();
        assert_eq!(
            (gone.status, gone.left_at, gone.to_class.as_deref()),
            (MemberStatus::Left, Some(9), Some("new"))
        );
        assert!(!gone.removed);
        assert_eq!(
            db.classes[1].current(LEA).unwrap().from_class.as_deref(),
            Some("old")
        );
    }

    #[test]
    fn other_subject_keeps_both_classes() {
        let mut fr = class("fr", "Français");
        fr.members.push(Member::active(LEA, Some(1)));
        let mut maths = class("maths", "Maths");
        invite_emails(&mut maths, &[LEA.into()], 2).unwrap();
        let mut db = db_with(vec![fr, maths]);
        assert_eq!(accept(&mut db, "maths", LEA, 3).unwrap(), None);
        assert!(db.is_member("fr", LEA) && db.is_member("maths", LEA));
    }

    #[test]
    fn cannot_join_without_invitation() {
        let mut db = db_with(vec![class("a", "Français")]);
        assert!(accept(&mut db, "a", LEA, 1).is_err());
        let mut c = class("b", "Français");
        c.members.push(Member::active(LEA, Some(1)));
        db.classes.push(c);
        assert!(
            accept(&mut db, "b", LEA, 2).is_err(),
            "déjà inscrit : rien à accepter"
        );
        assert!(decline(&mut db, "b", LEA, 2).is_err());
    }

    #[test]
    fn decline_keeps_student_out_and_reinvite_adds_a_new_stint() {
        let mut c = class("a", "Français");
        invite_emails(&mut c, &[LEA.into()], 1).unwrap();
        let mut db = db_with(vec![c]);
        decline(&mut db, "a", LEA, 2).unwrap();
        assert_eq!(db.classes[0].status_of(LEA), Some(MemberStatus::Declined));
        assert!(accept(&mut db, "a", LEA, 3).is_err());
        assert_eq!(
            invite_emails(&mut db.classes[0], &[LEA.into()], 4)
                .unwrap()
                .len(),
            1
        );
        assert_eq!(db.classes[0].members.len(), 2, "l'ancien passage est gardé");
        assert_eq!(db.classes[0].latest().len(), 1);
    }

    #[test]
    fn declined_twice_cannot_be_reinvited() {
        let mut c = class("a", "Français");
        invite_emails(&mut c, &[LEA.into()], 1).unwrap();
        let mut db = db_with(vec![c]);
        decline(&mut db, "a", LEA, 2).unwrap();
        invite_emails(&mut db.classes[0], &[LEA.into()], 3).unwrap();
        decline(&mut db, "a", LEA, 4).unwrap();
        assert!(invite_emails(&mut db.classes[0], &[LEA.into()], 5).is_err());
    }

    #[test]
    fn pending_invitation_hides_name_and_account() {
        let mut db = Db::default();
        db.users.insert(
            "u".into(),
            User {
                id: "u".into(),
                name: "Léa".into(),
                email: LEA.into(),
                pass_hash: String::new(),
                role: Role::Student,
                xp: 0,
                streak: 0,
                last_day: 0,
                badges: vec![],
                subject: String::new(),
                school: String::new(),
                check: None,
            },
        );
        let mut c = class("a", "Français");
        invite_emails(&mut c, &[LEA.into()], 1).unwrap();
        db.classes.push(c);
        let v = member_view(&db, db.classes[0].current(LEA).unwrap());
        assert_eq!(
            (v["name"].clone(), v["account"].clone()),
            (json!(null), json!(false))
        );
        accept(&mut db, "a", LEA, 2).unwrap();
        let v = member_view(&db, db.classes[0].current(LEA).unwrap());
        assert_eq!(v["name"], "Léa");
    }

    #[test]
    fn invitation_email_not_resent_within_a_day() {
        let mut c = class("a", "Français");
        invite_emails(&mut c, &[LEA.into()], 1_000).unwrap();
        assert!(
            !recently_emailed(&c, LEA, 1_000),
            "première invitation : email envoyé"
        );
        remove(&mut c, LEA, 1_001).unwrap();
        invite_emails(&mut c, &[LEA.into()], 1_002).unwrap();
        assert!(recently_emailed(&c, LEA, 1_002));
        assert!(!recently_emailed(&c, LEA, 1_000 + MAIL_COOLDOWN_SECS));
        let mails = invitation_mails(
            &db_with(vec![]),
            &c,
            &[LEA.into()],
            1_002,
            &Mailer::disabled(),
        );
        assert!(mails.is_empty());
    }

    #[test]
    fn inviting_twice_does_nothing() {
        let mut c = class("a", "Français");
        assert_eq!(
            invite_emails(&mut c, &[LEA.into(), LEA.into()], 1)
                .unwrap()
                .len(),
            1
        );
        assert!(invite_emails(&mut c, &[LEA.into()], 2).unwrap().is_empty());
        c.current_mut(LEA).unwrap().status = MemberStatus::Active;
        assert!(invite_emails(&mut c, &[LEA.into()], 3).unwrap().is_empty());
        assert_eq!(c.members.len(), 1);
    }

    #[test]
    fn class_size_is_capped() {
        let mut c = class("a", "Français");
        let many: Vec<String> = (0..MAX_CLASS_SIZE).map(|i| format!("e{i}@a.fr")).collect();
        invite_emails(&mut c, &many, 1).unwrap();
        assert!(invite_emails(&mut c, &[LEA.into()], 2).is_err());
        remove(&mut c, "e0@a.fr", 3).unwrap();
        assert!(
            invite_emails(&mut c, &[LEA.into()], 4).is_ok(),
            "un départ libère une place"
        );
    }

    #[test]
    fn teacher_removal_is_traced() {
        let mut c = class("a", "Français");
        c.members.push(Member::active(LEA, Some(1)));
        remove(&mut c, LEA, 7).unwrap();
        let m = c.current(LEA).unwrap();
        assert_eq!(
            (m.status, m.left_at, m.removed),
            (MemberStatus::Left, Some(7), true)
        );
        assert!(remove(&mut c, LEA, 8).is_err());
    }

    #[test]
    fn old_email_list_becomes_active_members() {
        let db_json = serde_json::to_string(&json!({
            "users": {}, "sessions": {}, "classes": [{
                "id": "a", "name": "2de B", "teacher_id": "t", "emails": [" Lea@Ripo.app "]
            }, {
                "id": "b", "name": "2de C", "teacher_id": "t", "emails": [LEA]
            }], "assignments": [], "submissions": [], "duels": [], "hunts": {}
        }))
        .unwrap();
        let dir = std::env::temp_dir().join(format!("ripo-classes-{}", new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("db.json");
        std::fs::write(&path, db_json).unwrap();
        let db = Db::load(path.to_str().unwrap());
        assert!(db.is_member("a", LEA), "adresse normalisée");
        assert!(!db.is_member("b", LEA), "une seule classe par matière");
        assert_eq!(db.classes[1].status_of(LEA), Some(MemberStatus::Left));
        assert_eq!(db.classes[0].subject, "Français");
        assert!(db.classes[0].emails.is_empty());
        let saved = serde_json::to_value(&db).unwrap();
        assert!(saved["classes"][0].get("emails").is_none());
        std::fs::remove_dir_all(dir).ok();
    }
}
