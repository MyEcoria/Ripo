mod account;
mod ai;
mod auth;
mod classes;
mod db;
mod hunt;
mod mail;
mod presence;
mod routes;

use std::sync::{Arc, Mutex};

use axum::extract::DefaultBodyLimit;
use tower_http::cors::CorsLayer;

use auth::hash_password;
use db::*;

/// Vrai si la variable d'environnement SEED_DEMO vaut 1.
fn seed_enabled() -> bool {
    std::env::var("SEED_DEMO").as_deref() == Ok("1")
}

/// Données de démonstration au premier démarrage (seulement si SEED_DEMO=1).
fn seed(db: &mut Db) {
    if !db.users.is_empty() {
        return;
    }
    let mk = |name: &str, email: &str, role: Role| User {
        id: new_id(),
        name: name.into(),
        email: email.into(),
        pass_hash: hash_password("demo1234"),
        role,
        xp: 0,
        streak: 0,
        last_day: 0,
        badges: vec![],
        subject: if role == Role::Teacher {
            "Français".into()
        } else {
            String::new()
        },
        school: String::new(),
        check: None,
    };
    let teacher = mk("Mme Martin", "prof@ripo.app", Role::Teacher);
    let student = mk("Léa", "eleve@ripo.app", Role::Student);
    let class = Class {
        id: new_id(),
        name: "2de B".into(),
        teacher_id: teacher.id.clone(),
        subject: "Français".into(),
        members: [student.email.as_str(), "camille@ripo.app", "noah@ripo.app"]
            .iter()
            .map(|e| Member::active(e, Some(now())))
            .collect(),
        emails: vec![],
    };
    let mk_a = |kind: &str, title: &str, instr: &str, due: &str| Assignment {
        id: new_id(),
        class_id: class.id.clone(),
        teacher_id: teacher.id.clone(),
        kind: kind.into(),
        title: title.into(),
        instructions: instr.into(),
        due: due.into(),
        duel: true,
        hunt: true,
        answer_mode: "Au choix".into(),
        created: now(),
    };
    db.assignments.push(mk_a(
        "Dissertation",
        "Les réseaux sociaux rapprochent-ils les gens ?",
        "Rédige une introduction, deux parties avec des exemples et une conclusion.",
        "2026-12-07",
    ));
    db.assignments.push(mk_a(
        "Rédaction",
        "Raconte un souvenir qui t’a marqué",
        "",
        "2026-12-10",
    ));
    db.classes.push(class);
    db.users.insert(teacher.id.clone(), teacher);
    db.users.insert(student.id.clone(), student);
}

#[tokio::main]
async fn main() {
    let _ = dotenvy::dotenv(); // charge backend/.env s'il existe
    let args: Vec<String> = std::env::args().collect();
    if args.get(1).map(String::as_str) == Some("--test-email") {
        let Some(to) = args.get(2) else {
            eprintln!("Usage : ripo-backend --test-email <adresse>");
            std::process::exit(2);
        };
        let m = mail::Mailer::from_env();
        match m.send_now(to, mail::test_mail(&m)).await {
            Ok(()) => println!("Email de test accepté par le serveur SMTP."),
            Err(e) => {
                eprintln!("Échec de l'envoi : {e}");
                std::process::exit(1);
            }
        }
        return;
    }
    let path = std::env::var("RIPO_DATA").unwrap_or_else(|_| "data.json".into());
    let mut db = Db::load(&path);
    if seed_enabled() {
        seed(&mut db);
    }
    db.save(&path);
    let ai = ai::Ai::from_env();
    println!(
        "IA Claude : {}",
        if ai.enabled() {
            format!("activée ({})", ai.describe())
        } else {
            "désactivée (mode repli local)".to_string()
        }
    );
    let mail = mail::Mailer::from_env();
    println!(
        "Emails : {}",
        if mail.enabled() {
            "activés (SMTP)"
        } else {
            "désactivés (SMTP_HOST vide)"
        }
    );
    let state = AppState {
        db: Arc::new(Mutex::new(db)),
        ai: Arc::new(ai),
        mail: Arc::new(mail),
        path: Arc::new(path),
    };
    let app = routes::router(state)
        .layer(CorsLayer::permissive())
        .layer(DefaultBodyLimit::max(30 * 1024 * 1024));
    let port = std::env::var("PORT").unwrap_or_else(|_| "8080".into());
    let listener = tokio::net::TcpListener::bind(format!("0.0.0.0:{port}"))
        .await
        .unwrap();
    println!("API Ripo v{} sur http://localhost:{port}", routes::VERSION);
    axum::serve(listener, app).await.unwrap();
}
