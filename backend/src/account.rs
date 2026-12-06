//! Confirmation de l'adresse email à la création du compte.
//!
//! Quand les emails sont activés, un compte neuf reste inactif tant que son titulaire n'a pas
//! ouvert le lien reçu par email (élèves : dans l'app, `ripo://app/confirmer?token=…` ;
//! professeurs : sur le site, `/confirmer?token=…`) PUIS ne s'est connecté avec ce lien.
//! Le compte s'active à cette connexion : il faut le jeton ET le mot de passe. Sans cela,
//! quelqu'un qui inscrirait l'adresse d'un autre avec son propre mot de passe récupérerait le
//! compte dès que la victime clique sur l'email. Une nouvelle inscription sur une adresse
//! pas encore confirmée remplace le compte en attente.
//! Sans SMTP (démo, développement), les comptes sont actifs tout de suite.

use axum::extract::State;
use axum::Json;
use serde::Deserialize;
use serde_json::json;

use crate::auth::ApiError;
use crate::db::*;
use crate::mail::Mailer;
use crate::routes::{save, ApiResult};

/// Durée de validité d'un lien de confirmation.
pub const CONFIRM_TTL_SECS: u64 = 48 * 3600;
/// Délai minimal entre deux envois du lien à la même adresse.
pub const RESEND_GAP_SECS: u64 = 60;

/// # Le compte doit-il confirmer son adresse ? (oui dès que les emails partent)
pub fn needs_confirmation(m: &Mailer) -> bool {
    m.enabled()
}

/// # Nouvelle confirmation en attente (jeton aléatoire de 256 bits, en hexadécimal)
pub fn new_check(at: u64) -> EmailCheck {
    let bytes: [u8; 32] = rand::random();
    EmailCheck {
        token: bytes.iter().map(|b| format!("{b:02x}")).collect(),
        expires: at + CONFIRM_TTL_SECS,
        sent: at,
    }
}

/// # Compte jamais confirmé dont le lien a expiré : l'adresse peut être reprise
pub fn unconfirmed_expired(u: &User, at: u64) -> bool {
    u.check.as_ref().is_some_and(|c| c.expires <= at)
}

fn invalid_link() -> ApiError {
    ApiError::bad(
        "Ce lien de confirmation n'est plus valable. Connecte-toi pour en recevoir un nouveau.",
    )
}

fn well_formed(token: &str) -> bool {
    token.len() == 64 && token.chars().all(|c| c.is_ascii_hexdigit())
}

/// # Vérifie un lien de confirmation (sans activer le compte)
///
/// ## Returns
/// L'email et le rôle du compte en attente.
///
/// ## Raises
/// `400` si le jeton est inconnu, déjà utilisé ou expiré.
pub fn check_link(db: &Db, token: &str, at: u64) -> Result<(String, Role), ApiError> {
    if !well_formed(token) {
        return Err(invalid_link());
    }
    db.users
        .values()
        .find(|u| u.check.as_ref().is_some_and(|c| c.token == token))
        .filter(|u| !unconfirmed_expired(u, at))
        .map(|u| (u.email.clone(), u.role))
        .ok_or_else(invalid_link)
}

/// # Active un compte à sa connexion (mot de passe déjà vérifié)
///
/// ## Raises
/// `400` si le jeton ne correspond pas à ce compte ou a expiré.
pub fn activate(u: &mut User, token: &str, at: u64) -> Result<(), ApiError> {
    let ok = well_formed(token)
        && !unconfirmed_expired(u, at)
        && u.check.as_ref().is_some_and(|c| c.token == token);
    if !ok {
        return Err(invalid_link());
    }
    u.check = None;
    Ok(())
}

/// # Libère l'adresse d'un compte jamais confirmé, pour une nouvelle inscription
///
/// ## Raises
/// `429` si un email vient de partir pour ce compte (moins de [`RESEND_GAP_SECS`]).
pub fn free_pending(db: &mut Db, email: &str, at: u64) -> Result<(), ApiError> {
    let Some(u) = db.users.values().find(|u| u.email == email) else {
        return Ok(());
    };
    let Some(c) = &u.check else {
        return Ok(());
    };
    if at.saturating_sub(c.sent) < RESEND_GAP_SECS && !unconfirmed_expired(u, at) {
        return Err(ApiError(
            axum::http::StatusCode::TOO_MANY_REQUESTS,
            "Un email vient d'être envoyé à cette adresse : attends une minute avant de réessayer."
                .into(),
        ));
    }
    let id = u.id.clone();
    db.users.remove(&id);
    db.sessions.retain(|_, uid| uid != &id);
    Ok(())
}

/// # Prépare un nouveau lien pour un compte non confirmé
///
/// ## Returns
/// `(prénom, rôle, jeton)` à envoyer, ou `None` (compte inconnu, déjà confirmé, ou
/// dernier envoi trop récent) : la réponse au client est la même dans tous les cas.
pub fn renew(db: &mut Db, email: &str, at: u64) -> Option<(String, Role, String)> {
    let u = db.users.values_mut().find(|u| u.email == email)?;
    let c = u.check.as_ref()?;
    if at.saturating_sub(c.sent) < RESEND_GAP_SECS {
        return None;
    }
    let check = new_check(at);
    let token = check.token.clone();
    u.check = Some(check);
    let first = u.name.split_whitespace().next().unwrap_or("").to_string();
    Some((first, u.role, token))
}

#[derive(Deserialize)]
pub struct ConfirmBody {
    token: String,
}

/// `POST /api/auth/confirm` : vérifie le lien ; le compte s'active ensuite à la connexion.
pub async fn confirm_route(State(st): State<AppState>, Json(b): Json<ConfirmBody>) -> ApiResult {
    let db = st.db.lock().unwrap();
    let (email, role) = check_link(&db, b.token.trim(), now())?;
    Ok(Json(json!({ "ok": true, "email": email, "role": role })))
}

#[derive(Deserialize)]
pub struct ResendBody {
    email: String,
}

/// `POST /api/auth/resend` : renvoie le lien. Répond toujours `ok` (ne révèle pas les comptes).
pub async fn resend_route(State(st): State<AppState>, Json(b): Json<ResendBody>) -> ApiResult {
    let email = b.email.trim().to_lowercase();
    if email.len() > 254 {
        return Err(ApiError::bad("Adresse trop longue."));
    }
    let at = now();
    let mut db = st.db.lock().unwrap();
    let renewed = renew(&mut db, &email, at).filter(|_| st.mail.reserve_confirmation(at / 3600));
    if renewed.is_some() {
        save(&st, &db);
    }
    drop(db);
    if let Some((first, role, token)) = renewed {
        let mail = crate::mail::welcome(&st.mail, &first, role == Role::Teacher, 0, Some(&token));
        st.mail.send(&email, mail);
    }
    Ok(Json(json!({ "ok": true })))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn user(email: &str, check: Option<EmailCheck>) -> User {
        User {
            id: new_id(),
            name: "Léa Martin".into(),
            email: email.into(),
            pass_hash: String::new(),
            role: Role::Student,
            xp: 0,
            streak: 0,
            last_day: 0,
            badges: vec![],
            subject: String::new(),
            school: String::new(),
            check,
        }
    }

    fn db_with(u: User) -> Db {
        let mut db = Db::default();
        db.users.insert(u.id.clone(), u);
        db
    }

    #[test]
    fn token_is_random_hex_256_bits() {
        let (a, b) = (new_check(0), new_check(0));
        assert_eq!(a.token.len(), 64);
        assert!(a.token.chars().all(|c| c.is_ascii_hexdigit()));
        assert_ne!(a.token, b.token);
    }

    #[test]
    fn link_check_does_not_activate_and_login_does() {
        let check = new_check(100);
        let token = check.token.clone();
        let mut db = db_with(user("lea@x.fr", Some(check)));
        assert_eq!(
            check_link(&db, &token, 200).unwrap(),
            ("lea@x.fr".into(), Role::Student)
        );
        assert!(
            db.users.values().all(|u| u.check.is_some()),
            "le lien seul n'active rien"
        );
        let u = db.users.values_mut().next().unwrap();
        assert!(activate(u, &"0".repeat(64), 200).is_err());
        activate(u, &token, 200).unwrap();
        assert!(u.check.is_none());
        assert!(activate(u, &token, 201).is_err(), "lien à usage unique");
        assert!(check_link(&db, &token, 201).is_err());
    }

    #[test]
    fn expired_or_unknown_token_is_refused() {
        let check = new_check(0);
        let token = check.token.clone();
        let mut db = db_with(user("lea@x.fr", Some(check)));
        assert!(check_link(&db, &token, CONFIRM_TTL_SECS).is_err());
        assert!(check_link(&db, &"0".repeat(64), 1).is_err());
        assert!(check_link(&db, "", 1).is_err());
        let u = db.users.values_mut().next().unwrap();
        assert!(activate(u, &token, CONFIRM_TTL_SECS).is_err());
    }

    #[test]
    fn re_registering_replaces_pending_account_after_a_minute() {
        let mut db = db_with(user("lea@x.fr", Some(new_check(1_000))));
        assert!(
            free_pending(&mut db, "lea@x.fr", 1_010).is_err(),
            "trop tôt"
        );
        free_pending(&mut db, "lea@x.fr", 1_000 + RESEND_GAP_SECS).unwrap();
        assert!(db.users.is_empty());
        let mut db = db_with(user("lea@x.fr", None));
        free_pending(&mut db, "lea@x.fr", 9_999).unwrap();
        assert_eq!(
            db.users.len(),
            1,
            "un compte confirmé n'est jamais remplacé"
        );
    }

    #[test]
    fn renew_is_throttled_and_only_for_unconfirmed() {
        let mut db = db_with(user("lea@x.fr", Some(new_check(1_000))));
        assert!(renew(&mut db, "lea@x.fr", 1_010).is_none(), "trop tôt");
        let (first, _, token) = renew(&mut db, "lea@x.fr", 1_000 + RESEND_GAP_SECS).unwrap();
        assert_eq!(first, "Léa");
        assert!(
            check_link(&db, &token, 1_100).is_ok(),
            "le nouveau lien marche"
        );
        db.users.values_mut().next().unwrap().check = None;
        assert!(renew(&mut db, "lea@x.fr", 9_999).is_none(), "déjà confirmé");
        assert!(renew(&mut db, "autre@x.fr", 9_999).is_none());
    }

    #[test]
    fn confirmation_needs_working_mail() {
        assert!(!needs_confirmation(&Mailer::disabled()));
    }
}
