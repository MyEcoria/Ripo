use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};
use std::sync::{Arc, Mutex};
use std::time::{SystemTime, UNIX_EPOCH};

use crate::ai::Ai;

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
}

fn default_subject() -> String {
    "Français".into()
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Class {
    pub id: String,
    pub name: String,
    pub teacher_id: String,
    pub emails: Vec<String>,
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
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Duel {
    pub assignment_id: String,
    pub student_id: String,
    pub questions: Vec<String>,
    pub answers: Vec<DuelAnswer>,
    pub round_started: Option<u64>,
    pub xp: u32,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Fault {
    pub right: String,
    pub wrong: String,
    pub suffix: String,
    pub options: Vec<String>,
    pub rule: String,
}

#[derive(Clone, Serialize, Deserialize)]
pub struct Hunt {
    pub id: String,
    pub assignment_id: String,
    pub student_id: String,
    pub words: Vec<String>,
    pub faults: HashMap<usize, Fault>,
    pub fixed: HashSet<usize>,
    pub lives: u8,
    pub xp: u32,
    pub bonus: u32,
    pub finished: bool,
    pub won: bool,
    pub missed_rules: Vec<String>,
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
    pub path: Arc<String>,
}

pub fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

pub fn today() -> u64 {
    now() / 86_400
}

pub fn new_id() -> String {
    uuid::Uuid::new_v4().simple().to_string()
}

impl Db {
    pub fn save(&self, path: &str) {
        if let Ok(json) = serde_json::to_string(self) {
            let _ = std::fs::write(path, json);
        }
    }

    pub fn load(path: &str) -> Db {
        std::fs::read_to_string(path)
            .ok()
            .and_then(|s| serde_json::from_str(&s).ok())
            .unwrap_or_default()
    }

    pub fn user_by_email(&self, email: &str) -> Option<&User> {
        self.users.values().find(|u| u.email == email)
    }

    /// Ajoute de l'XP et met à jour la série (un jour d'activité de suite = +1).
    pub fn add_xp(&mut self, user_id: &str, xp: u32) {
        if let Some(u) = self.users.get_mut(user_id) {
            u.xp += xp;
            let day = today();
            if u.last_day != day {
                u.streak = if u.last_day + 1 == day { u.streak + 1 } else { 1 };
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

    pub fn is_member(&self, class_id: &str, email: &str) -> bool {
        self.classes
            .iter()
            .any(|c| c.id == class_id && c.emails.iter().any(|e| e == email))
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

    pub fn hunt_for(&self, assignment_id: &str, student_id: &str) -> Option<&Hunt> {
        self.hunts
            .values()
            .find(|h| h.assignment_id == assignment_id && h.student_id == student_id)
    }
}
