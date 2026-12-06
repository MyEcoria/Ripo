//! Réglage CORS de l'API : aucune origine n'est autorisée par défaut.
//!
//! Le site est servi par nginx qui relaie `/api` (même origine) et l'app mobile n'est pas
//! soumise au CORS : il n'y a donc rien à ouvrir. Pour un site hébergé ailleurs, lister ses
//! origines dans `RIPO_CORS_ORIGINS` (séparées par des virgules).

use axum::http::{header, HeaderValue, Method};
use tower_http::cors::CorsLayer;

/// # Origines autorisées d'après une liste séparée par des virgules
///
/// ## Args
/// - `raw` : valeur de `RIPO_CORS_ORIGINS` (peut être vide).
///
/// ## Returns
/// Les origines valides ; les entrées vides, invalides ou `*` sont ignorées.
///
/// ## Example
/// ```ignore
/// parse_origins("https://a.fr, https://b.fr").len() == 2
/// ```
pub fn parse_origins(raw: &str) -> Vec<HeaderValue> {
    raw.split(',')
        .map(str::trim)
        .filter(|o| !o.is_empty() && *o != "*")
        .filter_map(|o| o.parse().ok())
        .collect()
}

/// # Couche CORS construite depuis `RIPO_CORS_ORIGINS`
///
/// ## Returns
/// Une couche qui n'autorise que les origines listées (aucune si la variable est absente).
pub fn layer_from_env() -> CorsLayer {
    let origins = parse_origins(&std::env::var("RIPO_CORS_ORIGINS").unwrap_or_default());
    CorsLayer::new()
        .allow_origin(origins)
        .allow_methods([Method::GET, Method::POST, Method::PUT, Method::DELETE])
        .allow_headers([header::CONTENT_TYPE, header::AUTHORIZATION])
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn garde_les_origines_valides() {
        let o = parse_origins("https://a.fr, https://b.fr");
        assert_eq!(o, vec!["https://a.fr", "https://b.fr"]);
    }

    #[test]
    fn ignore_vide_et_joker() {
        assert!(parse_origins("").is_empty());
        assert!(parse_origins(" , * ").is_empty());
    }

    #[test]
    fn ignore_les_valeurs_invalides() {
        let o = parse_origins("https://a.fr,\nbad\u{7f}");
        assert_eq!(o, vec!["https://a.fr"]);
    }
}
