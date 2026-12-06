//! Présence de l'élève pendant un jeu, mesurée par les capteurs de mouvement du téléphone.
//!
//! Le téléphone n'envoie qu'un résumé par manche (des proportions), jamais les mesures brutes
//! ni d'image : tout le calcul des capteurs se fait sur l'appareil.

use serde::{Deserialize, Serialize};

/// Absence tolérée hors de l'application pendant une manche (notification, faux contact).
const HIDDEN_GRACE_MS: u32 = 1_500;
/// Facteur de confiance quand le téléphone n'a rien pu mesurer (capteurs absents ou refusés).
const UNVERIFIED: f32 = 0.85;
/// Facteur de confiance par test quitté puis relancé.
const PER_RESTART: f32 = 0.9;
/// Sous ce taux de présence, le professeur est prévenu.
const LOW_PRESENCE: f32 = 0.6;

/// Résumé d'une manche envoyé par le téléphone.
#[derive(Clone, Copy, Default, Serialize, Deserialize, PartialEq, Debug)]
#[serde(default)]
pub struct Presence {
    /// Part du temps où le téléphone était tenu en main (léger tremblement), `None` sans capteur.
    pub hand: Option<f32>,
    /// Part du temps où l'écran était levé face à l'élève (pas posé à plat), `None` sans capteur.
    pub facing: Option<f32>,
    /// Temps passé hors de l'application pendant la manche.
    pub hidden_ms: u32,
}

/// Bilan de présence d'un élève sur ses jeux, pour le professeur.
#[derive(Debug, PartialEq)]
pub struct Check {
    /// Multiplie l'indice de confiance (1 = rien à signaler).
    pub factor: f32,
    /// Remarque à afficher, la plus grave d'abord.
    pub note: Option<&'static str>,
    /// Taux de présence moyen en %, `None` si rien n'a été mesuré.
    pub percent: Option<u32>,
}

/// Proportion bornée entre 0 et 1 ; une valeur invalide compte comme « non mesurée ».
fn ratio(v: Option<f32>) -> Option<f32> {
    v.filter(|x| x.is_finite()).map(|x| x.clamp(0.0, 1.0))
}

impl Presence {
    /// # Nettoie un résumé reçu du téléphone
    ///
    /// ## Returns
    /// Le résumé, proportions bornées entre 0 et 1 et absence plafonnée à une heure.
    ///
    /// ## Example
    /// `Presence { hand: Some(3.0), ..Default::default() }.clean().hand == Some(1.0)`
    pub fn clean(self) -> Self {
        Presence {
            hand: ratio(self.hand),
            facing: ratio(self.facing),
            hidden_ms: self.hidden_ms.min(3_600_000),
        }
    }

    /// L'élève a quitté l'application plus qu'un court instant.
    pub fn left_app(&self) -> bool {
        self.hidden_ms > HIDDEN_GRACE_MS
    }

    /// # Note de présence d'une manche
    ///
    /// ## Returns
    /// De 0 à 1 : la pire des deux mesures (en main, face à l'élève), divisée par deux si l'élève
    /// a quitté l'application ; `None` si le téléphone n'a rien mesuré et que l'élève est resté.
    ///
    /// ## Example
    /// `Presence { hand: Some(0.9), facing: Some(0.5), hidden_ms: 0 }.score() == Some(0.5)`
    pub fn score(&self) -> Option<f32> {
        let sensors = match (self.hand, self.facing) {
            (Some(h), Some(f)) => Some(h.min(f)),
            (one, None) | (None, one) => one,
        };
        match (sensors, self.left_app()) {
            (Some(s), true) => Some(s * 0.5),
            (None, true) => Some(0.5),
            (s, false) => s,
        }
    }
}

/// # Bilan de présence sur toutes les manches jouées
///
/// ## Args
/// - `rounds` : le résumé de chaque manche jouée (`None` pour une manche jouée avant les capteurs).
/// - `restarts` : nombre de fois où l'élève a quitté un test en cours puis l'a relancé.
///
/// ## Returns
/// Le facteur à appliquer à l'indice de confiance, la remarque pour le professeur et le taux moyen.
///
/// ## Example
/// `check(&[], 0).factor == 1.0` (rien joué, rien à signaler)
pub fn check(rounds: &[Option<Presence>], restarts: u32) -> Check {
    let measured: Vec<&Presence> = rounds.iter().flatten().collect();
    let scores: Vec<f32> = measured.iter().filter_map(|p| p.score()).collect();
    let mean = (!scores.is_empty()).then(|| scores.iter().sum::<f32>() / scores.len() as f32);
    let base = match mean {
        Some(m) => 0.5 + 0.5 * m,
        None if measured.is_empty() => 1.0,
        None => UNVERIFIED,
    };
    let note = if measured.iter().any(|p| p.left_app()) {
        Some("A quitté l'appli pendant un jeu")
    } else if restarts > 0 {
        Some("Jeu quitté puis relancé")
    } else if mean.is_some_and(|m| m < LOW_PRESENCE) {
        Some("Téléphone posé ou pas face à l'élève")
    } else if mean.is_none() && !measured.is_empty() {
        Some("Capteurs non vérifiés")
    } else {
        None
    };
    Check {
        factor: base * PER_RESTART.powi(restarts.min(10) as i32),
        note,
        percent: mean.map(|m| (m * 100.0).round() as u32),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn p(hand: f32, facing: f32, hidden_ms: u32) -> Option<Presence> {
        Some(Presence {
            hand: Some(hand),
            facing: Some(facing),
            hidden_ms,
        })
    }

    #[test]
    fn clean_bounds_ratios_and_drops_invalid_values() {
        let c = Presence {
            hand: Some(4.0),
            facing: Some(f32::NAN),
            hidden_ms: u32::MAX,
        }
        .clean();
        assert_eq!(
            c,
            Presence {
                hand: Some(1.0),
                facing: None,
                hidden_ms: 3_600_000
            }
        );
        assert_eq!(
            Presence {
                hand: Some(-1.0),
                ..Default::default()
            }
            .clean()
            .hand,
            Some(0.0)
        );
    }

    #[test]
    fn round_score_takes_the_worst_sensor_and_halves_when_app_left() {
        assert_eq!(p(0.9, 0.5, 0).unwrap().score(), Some(0.5));
        assert_eq!(p(1.0, 1.0, 5_000).unwrap().score(), Some(0.5));
        assert_eq!(p(1.0, 1.0, 1_000).unwrap().score(), Some(1.0));
        assert_eq!(Presence::default().score(), None);
        assert_eq!(
            Presence {
                hidden_ms: 9_000,
                ..Default::default()
            }
            .score(),
            Some(0.5)
        );
    }

    #[test]
    fn phone_in_hand_facing_the_student_keeps_full_confidence() {
        let c = check(&[p(1.0, 1.0, 0), p(1.0, 1.0, 0)], 0);
        assert_eq!(
            c,
            Check {
                factor: 1.0,
                note: None,
                percent: Some(100)
            }
        );
    }

    #[test]
    fn phone_left_on_the_table_lowers_confidence() {
        let c = check(&[p(0.0, 0.1, 0), p(0.1, 0.0, 0)], 0);
        assert_eq!(c.note, Some("Téléphone posé ou pas face à l'élève"));
        assert_eq!(c.percent, Some(0));
        assert!((c.factor - 0.5).abs() < 1e-6);
    }

    #[test]
    fn leaving_the_app_is_reported_first() {
        let c = check(&[p(1.0, 1.0, 8_000)], 2);
        assert_eq!(c.note, Some("A quitté l'appli pendant un jeu"));
        assert!(c.factor < 0.75 * 0.9);
    }

    #[test]
    fn restarts_lower_confidence_and_are_reported() {
        let c = check(&[p(1.0, 1.0, 0)], 1);
        assert_eq!(c.note, Some("Jeu quitté puis relancé"));
        assert!((c.factor - 0.9).abs() < 1e-6);
    }

    #[test]
    fn no_sensor_gives_a_mild_penalty_but_legacy_games_none() {
        let unverified = check(&[Some(Presence::default())], 0);
        assert_eq!(unverified.note, Some("Capteurs non vérifiés"));
        assert!((unverified.factor - UNVERIFIED).abs() < 1e-6);
        assert_eq!(
            check(&[None, None], 0),
            Check {
                factor: 1.0,
                note: None,
                percent: None
            }
        );
    }
}
