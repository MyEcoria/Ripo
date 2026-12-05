use argon2::password_hash::{PasswordHash, SaltString};
use argon2::{Argon2, PasswordHasher, PasswordVerifier};
use axum::extract::FromRequestParts;
use axum::http::{request::Parts, StatusCode};
use axum::response::{IntoResponse, Response};
use axum::Json;
use serde_json::json;

use crate::db::{AppState, Role, User};

#[derive(Debug)]
pub struct ApiError(pub StatusCode, pub String);

impl ApiError {
    pub fn bad(msg: &str) -> ApiError {
        ApiError(StatusCode::BAD_REQUEST, msg.to_string())
    }
    pub fn not_found(msg: &str) -> ApiError {
        ApiError(StatusCode::NOT_FOUND, msg.to_string())
    }
    pub fn forbidden() -> ApiError {
        ApiError(StatusCode::FORBIDDEN, "Action non autorisée".into())
    }
    pub fn conflict(msg: &str) -> ApiError {
        ApiError(StatusCode::CONFLICT, msg.to_string())
    }
}

impl IntoResponse for ApiError {
    fn into_response(self) -> Response {
        (self.0, Json(json!({ "error": self.1 }))).into_response()
    }
}

/// Hache un mot de passe avec Argon2 (bloquant : hors runtime async, sinon `hash_password_async`).
pub fn hash_password(pw: &str) -> String {
    let bytes: [u8; 16] = rand::random();
    let salt = SaltString::encode_b64(&bytes).expect("sel");
    Argon2::default()
        .hash_password(pw.as_bytes(), &salt)
        .map(|h| h.to_string())
        .unwrap_or_default()
}

/// Vérifie un mot de passe contre son hachage (bloquant : sinon `check_password_async`).
pub fn check_password(pw: &str, hash: &str) -> bool {
    PasswordHash::new(hash)
        .map(|h| Argon2::default().verify_password(pw.as_bytes(), &h).is_ok())
        .unwrap_or(false)
}

/// Hache un mot de passe sur un thread bloquant, sans geler le runtime.
pub async fn hash_password_async(pw: String) -> String {
    tokio::task::spawn_blocking(move || hash_password(&pw))
        .await
        .unwrap_or_default()
}

/// Vérifie un mot de passe sur un thread bloquant, sans geler le runtime.
pub async fn check_password_async(pw: String, hash: String) -> bool {
    tokio::task::spawn_blocking(move || check_password(&pw, &hash))
        .await
        .unwrap_or(false)
}

/// Utilisateur connecté, lu depuis l'en-tête `Authorization: Bearer <jeton>`.
pub struct Auth(pub User);

impl Auth {
    pub fn require(self, role: Role) -> Result<User, ApiError> {
        if self.0.role == role {
            Ok(self.0)
        } else {
            Err(ApiError::forbidden())
        }
    }
}

impl FromRequestParts<AppState> for Auth {
    type Rejection = ApiError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, ApiError> {
        let unauthorized = || ApiError(StatusCode::UNAUTHORIZED, "Connexion requise".into());
        let token = parts
            .headers
            .get("authorization")
            .and_then(|v| v.to_str().ok())
            .and_then(|v| v.strip_prefix("Bearer "))
            .ok_or_else(unauthorized)?;
        let db = state.db.lock().unwrap();
        let uid = db.sessions.get(token).ok_or_else(unauthorized)?;
        db.users
            .get(uid)
            .cloned()
            .map(Auth)
            .ok_or_else(unauthorized)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hash_then_check_roundtrip() {
        let h = hash_password("secret123");
        assert!(check_password("secret123", &h));
        assert!(!check_password("autre", &h));
    }

    #[test]
    fn check_rejects_invalid_hash() {
        assert!(!check_password("secret123", "pas-un-hash"));
    }

    #[tokio::test]
    async fn async_roundtrip() {
        let h = hash_password_async("secret123".into()).await;
        assert!(check_password_async("secret123".into(), h.clone()).await);
        assert!(!check_password_async("autre".into(), h).await);
    }
}
