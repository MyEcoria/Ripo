use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::io::Write;
use std::sync::{Arc, Mutex};
use std::time::{SystemTime, UNIX_EPOCH};

use crate::ai::Ai;
use crate::mail::Mailer;
use crate::presence::Presence;

pub const XP_PER_LEVEL: u32 = 500;

#[derive(Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Debug)]
#[serde(rename_all = "lowercase")]
pub enum Role {
    Student,
    Teacher,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct User {
    pub id: String,
    pub name: String,
    pub email: String,
    pub pass_hash: String,
    pub role: Role,
    pub xp: u32,
    pub streak: u32,
    pub last_day: u64,
    pub badges: Vec<String>,
    /// Matière enseignée (professeurs). Les anciens comptes sans valeur enseignent le français.
    #[serde(default = "default_subject")]
    pub subject: String,
    /// Établissement (professeurs).
    #[serde(default)]
    pub school: String,
    /// Confirmation de l'adresse email en attente ; absente = compte actif.
    #[serde(default)]
    pub check: Option<EmailCheck>,
}

/// Lien de confirmation envoyé par email, pas encore ouvert.
#[derive(Clone, Serialize, Deserialize, Debug, PartialEq)]
pub struct EmailCheck {
    pub token: String,
    /// Fin de validité (secondes Unix).
    pub expires: u64,
    /// Dernier envoi (anti-rafale des renvois).
    pub sent: u64,
}

fn default_subject() -> String {
    "Français".into()
}

/// État d'un élève dans une classe.
#[derive(Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Debug)]
#[serde(rename_all = "lowercase")]
pub enum MemberStatus {
    /// Invité par le professeur, pas encore accepté dans l'app.
    Invited,
    /// Élève de la classe : il voit ses devoirs.
    Active,
    /// Parti (changement de classe) ou retiré par le professeur.
    Left,
    /// A refusé l'invitation.
    Declined,
}

/// Un passage d'un élève dans une classe. Une réinvitation ajoute un nouveau passage :
/// l'historique (arrivées, départs, changements de classe) n'est jamais effacé.
#[derive(Clone, Serialize, Deserialize, PartialEq, Debug)]
pub struct Member {
    pub email: String,
    pub status: MemberStatus,
    #[serde(default)]
    pub invited_at: u64,
    /// Arrivée dans la classe (0 : inscrit avant l'historique, date inconnue).
    #[serde(default)]
    pub joined_at: Option<u64>,
    /// Départ, retrait ou refus.
    #[serde(default)]
    pub left_at: Option<u64>,
    /// Classe quittée pour arriver ici.
    #[serde(default)]
    pub from_class: Option<String>,
    /// Classe rejointe en partant d'ici.
    #[serde(default)]
    pub to_class: Option<String>,
    /// Retiré par le professeur (et non parti de lui-même vers une autre classe).
    #[serde(default)]
    pub removed: bool,
}

impl Member {
    /// # Nouvelle invitation
    ///
    /// ## Example
    /// `Member::invited("lea@ripo.app", now())`
    pub fn invited(email: &str, at: u64) -> Member {
        Member {
            email: email.to_string(),
            status: MemberStatus::Invited,
            invited_at: at,
            joined_at: None,
            left_at: None,
            from_class: None,
            to_class: None,
            removed: false,
        }
    }

    /// # Élève déjà dans la classe (données de démo, anciennes bases)
    pub fn active(email: &str, at: Option<u64>) -> Member {
        Member {
            status: MemberStatus::Active,
            joined_at: at,
            ..Member::invited(email, at.unwrap_or(0))
        }
    }
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Class {
    pub id: String,
    pub name: String,
    pub teacher_id: String,
    /// Matière de la classe : un élève n'est que dans une classe par matière.
    #[serde(default)]
    pub subject: String,
    #[serde(default)]
    pub members: Vec<Member>,
    /// Ancien format (liste d'adresses) : converti en membres au chargement.
    #[serde(default, skip_serializing)]
    pub emails: Vec<String>,
}

impl Class {
    /// # Passage actuel d'un élève (le plus récent)
    ///
    /// ## Returns
    /// `None` si l'élève n'a jamais été invité dans cette classe.
    pub fn current(&self, email: &str) -> Option<&Member> {
        self.members.iter().rev().find(|m| m.email == email)
    }

    /// # Passage actuel d'un élève, modifiable
    pub fn current_mut(&mut self, email: &str) -> Option<&mut Member> {
        self.members.iter_mut().rev().find(|m| m.email == email)
    }

    /// # L'élève est-il dans cet état aujourd'hui ?
    pub fn status_of(&self, email: &str) -> Option<MemberStatus> {
        self.current(email).map(|m| m.status)
    }

    /// # Passages actuels, un par élève, dans l'ordre d'arrivée
    pub fn latest(&self) -> Vec<&Member> {
        let mut out: Vec<&Member> = vec![];
        for m in &self.members {
            if let Some(i) = out.iter().position(|x| x.email == m.email) {
                out.remove(i);
            }
            out.push(m);
        }
        out
    }

    /// # Convertit l'ancien format et fixe la matière manquante
    fn migrate(&mut self, teacher_subject: Option<&str>) {
        for e in std::mem::take(&mut self.emails) {
            let e = e.trim().to_lowercase();
            if self.current(&e).is_none() {
                self.members.push(Member::active(&e, Some(0)));
            }
        }
        if self.subject.trim().is_empty() {
            self.subject = teacher_subject.unwrap_or("Français").to_string();
        }
    }
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Assignment {
    pub id: String,
    pub class_id: String,
    pub teacher_id: String,
    pub kind: String,
    pub title: String,
    pub instructions: String,
    pub due: String,
    pub duel: bool,
    pub hunt: bool,
    pub answer_mode: String,
    pub created: u64,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Submission {
    pub assignment_id: String,
    pub student_id: String,
    pub pages: Vec<String>,
    pub text: String,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct DuelAnswer {
    pub text: String,
    pub secs: u32,
    pub score: f32,
    pub late: bool,
    /// Note de l'IA (0 à 100) : la réponse montre-t-elle que l'élève connaît sa copie ?
    #[serde(default)]
    pub ai_score: Option<u32>,
    /// Avis de l'IA pour le professeur.
    #[serde(default)]
    pub verdict: Option<String>,
    /// Résumé des capteurs du téléphone pendant la manche.
    #[serde(default)]
    pub presence: Option<Presence>,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Duel {
    pub assignment_id: String,
    pub student_id: String,
    pub questions: Vec<String>,
    pub answers: Vec<DuelAnswer>,
    pub round_started: Option<u64>,
    pub xp: u32,
    /// Manches quittées puis relancées (une nouvelle question est alors posée).
    #[serde(default)]
    pub restarts: u32,
    /// Tentative annulée (l'élève a quitté l'app) : nouvelles questions au prochain départ.
    #[serde(default)]
    pub fresh: bool,
}

/// Une manche de « Qui a écrit ça ? » : une phrase, montrée telle quelle ou reformulée.
#[derive(Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Round {
    pub original: String,
    pub shown: String,
    pub is_original: bool,
    pub started_ms: Option<u64>,
    pub answer: Option<bool>,
    pub correct: bool,
    pub late: bool,
    pub ms: Option<u64>,
    /// Résumé des capteurs du téléphone pendant la manche.
    pub presence: Option<Presence>,
}

#[derive(Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Hunt {
    pub id: String,
    pub assignment_id: String,
    pub student_id: String,
    pub rounds: Vec<Round>,
    pub xp: u32,
    pub bonus: u32,
    pub finished: bool,
    pub won: bool,
    /// Phrases abandonnées en quittant la partie (comptées fausses), ou parties annulées.
    pub restarts: u32,
    /// Partie annulée (l'élève a quitté l'app) : nouvelles phrases au prochain départ.
    pub fresh: bool,
}

#[derive(Default, Serialize, Deserialize)]
pub struct Db {
    pub users: HashMap<String, User>,
    pub sessions: HashMap<String, String>,
    pub classes: Vec<Class>,
    pub assignments: Vec<Assignment>,
    pub submissions: Vec<Submission>,
    pub duels: Vec<Duel>,
    pub hunts: HashMap<String, Hunt>,
}

#[derive(Clone)]
pub struct AppState {
    pub db: Arc<Mutex<Db>>,
    pub ai: Arc<Ai>,
    pub mail: Arc<Mailer>,
    pub path: Arc<String>,
}

pub fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

/// Millisecondes depuis l'époque Unix (chronomètre des manches).
pub fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

pub fn today() -> u64 {
    now() / 86_400
}

pub fn new_id() -> String {
    uuid::Uuid::new_v4().simple().to_string()
}

impl Db {
    /// Enregistre la base sans risque de fichier tronqué ; journalise les erreurs.
    pub fn save(&self, path: &str) {
        if let Err(e) = self.write_atomic(path) {
            eprintln!("Erreur d'enregistrement de {path} : {e}");
        }
    }

    /// Écrit dans `<path>.tmp`, force l'écriture disque, puis renomme sur `path`.
    fn write_atomic(&self, path: &str) -> std::io::Result<()> {
        let json = serde_json::to_vec(self)?;
        let tmp = format!("{path}.tmp");
        let mut file = std::fs::File::create(&tmp)?;
        file.write_all(&json)?;
        file.sync_all()?;
        drop(file);
        std::fs::rename(&tmp, path)
    }

    /// Charge la base ; arrête le programme si le fichier existe mais est illisible.
    pub fn load(path: &str) -> Db {
        Self::try_load(path).unwrap_or_else(|e| panic!("{e}"))
    }

    /// Base vide si le fichier est absent ; erreur (avec copie de secours) s'il est illisible.
    fn try_load(path: &str) -> Result<Db, String> {
        let text = match std::fs::read_to_string(path) {
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(Db::default()),
            other => other.map_err(|e| e.to_string()),
        };
        let mut db: Db = text
            .and_then(|s| serde_json::from_str(&s).map_err(|e| e.to_string()))
            .map_err(|cause| Self::quarantine(path, &cause))?;
        // Ancien format de la chasse (sans manches) : abandonné.
        db.hunts.retain(|_, h| !h.rounds.is_empty());
        let subjects: HashMap<String, String> = db
            .users
            .values()
            .map(|u| (u.id.clone(), u.subject.clone()))
            .collect();
        for c in &mut db.classes {
            c.migrate(subjects.get(&c.teacher_id).map(|s| s.as_str()));
        }
        db.one_class_per_subject();
        Ok(db)
    }

    /// Copie le fichier illisible en `<path>.bad-<secondes unix>` et décrit l'erreur.
    fn quarantine(path: &str, cause: &str) -> String {
        let bad = format!("{path}.bad-{}", now());
        let copy = match std::fs::copy(path, &bad) {
            Ok(_) => format!("copie conservée dans {bad}"),
            Err(e) => format!("copie de secours impossible : {e}"),
        };
        format!("Base {path} illisible ({cause}) ; {copy}. Démarrage arrêté pour ne pas écraser les données.")
    }

    pub fn user_by_email(&self, email: &str) -> Option<&User> {
        self.users.values().find(|u| u.email == email)
    }

    /// Ajoute de l'XP et met à jour la série (un jour d'activité de suite = +1).
    /// Retire l'XP d'une tentative annulée (sans descendre sous zéro).
    pub fn remove_xp(&mut self, user_id: &str, xp: u32) {
        if let Some(u) = self.users.get_mut(user_id) {
            u.xp = u.xp.saturating_sub(xp);
        }
    }

    pub fn add_xp(&mut self, user_id: &str, xp: u32) {
        if let Some(u) = self.users.get_mut(user_id) {
            u.xp += xp;
            let day = today();
            if u.last_day != day {
                u.streak = if u.last_day + 1 == day {
                    u.streak + 1
                } else {
                    1
                };
                u.last_day = day;
            }
        }
    }

    pub fn give_badge(&mut self, user_id: &str, badge: &str) {
        if let Some(u) = self.users.get_mut(user_id) {
            if !u.badges.iter().any(|b| b == badge) {
                u.badges.push(badge.to_string());
            }
        }
    }

    /// # Garde une seule classe active par élève et par matière (anciennes bases)
    ///
    /// La première classe trouvée est gardée ; dans les suivantes, l'élève est noté parti.
    fn one_class_per_subject(&mut self) {
        let mut seen: Vec<(String, String)> = vec![];
        for c in &mut self.classes {
            let subject = c.subject.trim().to_lowercase();
            for m in c
                .members
                .iter_mut()
                .filter(|m| m.status == MemberStatus::Active)
            {
                let key = (m.email.clone(), subject.clone());
                if seen.contains(&key) {
                    m.status = MemberStatus::Left;
                    m.left_at = Some(0);
                    m.removed = true;
                } else {
                    seen.push(key);
                }
            }
        }
    }

    pub fn is_member(&self, class_id: &str, email: &str) -> bool {
        self.classes
            .iter()
            .any(|c| c.id == class_id && c.status_of(email) == Some(MemberStatus::Active))
    }

    pub fn submission(&self, assignment_id: &str, student_id: &str) -> Option<&Submission> {
        self.submissions
            .iter()
            .find(|s| s.assignment_id == assignment_id && s.student_id == student_id)
    }

    pub fn duel(&self, assignment_id: &str, student_id: &str) -> Option<&Duel> {
        self.duels
            .iter()
            .find(|d| d.assignment_id == assignment_id && d.student_id == student_id)
    }

    pub fn duel_mut(&mut self, assignment_id: &str, student_id: &str) -> Option<&mut Duel> {
        self.duels
            .iter_mut()
            .find(|d| d.assignment_id == assignment_id && d.student_id == student_id)
    }

    pub fn hunt_for(&self, assignment_id: &str, student_id: &str) -> Option<&Hunt> {
        self.hunts
            .values()
            .find(|h| h.assignment_id == assignment_id && h.student_id == student_id)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Crée un dossier temporaire unique pour un test.
    fn temp_dir() -> std::path::PathBuf {
        let dir = std::env::temp_dir().join(format!("ripo-db-test-{}", new_id()));
        std::fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn save_then_load_roundtrip() {
        let dir = temp_dir();
        let path = dir.join("data.json").to_string_lossy().to_string();
        let mut db = Db::default();
        db.sessions.insert("tok".into(), "u1".into());
        db.save(&path);
        let loaded = Db::load(&path);
        assert_eq!(loaded.sessions.get("tok").map(String::as_str), Some("u1"));
        assert!(!dir.join("data.json.tmp").exists());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn missing_file_gives_empty_db() {
        let dir = temp_dir();
        let db = Db::try_load(&dir.join("absent.json").to_string_lossy()).unwrap();
        assert!(db.users.is_empty());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn corrupt_file_is_refused_and_backed_up() {
        let dir = temp_dir();
        let path = dir.join("data.json");
        std::fs::write(&path, "{pas du json").unwrap();
        assert!(Db::try_load(&path.to_string_lossy()).is_err());
        let backups = std::fs::read_dir(&dir)
            .unwrap()
            .filter_map(|e| e.ok())
            .filter(|e| {
                e.file_name()
                    .to_string_lossy()
                    .starts_with("data.json.bad-")
            })
            .count();
        assert_eq!(backups, 1);
        assert_eq!(std::fs::read_to_string(&path).unwrap(), "{pas du json");
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn legacy_hunts_are_dropped_on_load() {
        let dir = temp_dir();
        let path = dir.join("data.json").to_string_lossy().to_string();
        let old = r#"{"hunts":{"a":{"id":"a","assignment_id":"x","student_id":"s","words":[],"faults":{},"won":true}},"users":{},"sessions":{},"classes":[],"assignments":[],"submissions":[],"duels":[]}"#;
        std::fs::write(&path, old).unwrap();
        assert!(Db::load(&path).hunts.is_empty());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    #[should_panic(expected = "illisible")]
    fn load_panics_on_corrupt_file() {
        let dir = temp_dir();
        let path = dir.join("data.json");
        std::fs::write(&path, "nope").unwrap();
        Db::load(&path.to_string_lossy());
    }
}
