//! Envoi d'emails par SMTP : bienvenue à la création du compte, invitation dans une classe.
//!
//! Réglages dans `.env` (voir `.env.example`). Sans `SMTP_HOST`, rien n'est envoyé.
//! L'envoi se fait en tâche de fond : une panne du serveur mail ne bloque jamais une requête.

use lettre::message::Mailbox;
use lettre::transport::smtp::authentication::Credentials;
use lettre::{AsyncSmtpTransport, AsyncTransport, Message, Tokio1Executor};

/// Un email prêt à partir : sujet et texte.
#[derive(Debug, Clone, PartialEq)]
pub struct Mail {
    pub subject: String,
    pub body: String,
}

/// Chiffrement de la connexion au serveur SMTP (`SMTP_SECURITY`).
#[derive(Debug, Clone, Copy, PartialEq)]
enum Security {
    /// Connexion en clair puis STARTTLS obligatoire (port 587).
    StartTls,
    /// TLS dès la connexion (port 465).
    Tls,
    /// Aucun chiffrement : seulement pour un serveur de test local.
    None,
}

impl Security {
    /// # Lit `starttls`, `tls` ou `none` (STARTTLS par défaut)
    fn parse(s: &str) -> Result<Security, String> {
        match s.trim().to_lowercase().as_str() {
            "" | "starttls" => Ok(Security::StartTls),
            "tls" | "ssl" => Ok(Security::Tls),
            "none" => Ok(Security::None),
            other => Err(format!(
                "SMTP_SECURITY inconnu : {other} (starttls, tls ou none)"
            )),
        }
    }

    fn default_port(self) -> u16 {
        match self {
            Security::StartTls => 587,
            Security::Tls => 465,
            Security::None => 25,
        }
    }
}

/// Emails d'invitation qu'un professeur peut faire partir par jour (au-delà, l'invitation
/// est enregistrée mais sans email) : Ripo ne doit pas servir à envoyer du spam.
pub const DAILY_INVITES: u32 = 300;

/// Emails de confirmation (inscriptions et renvois) par heure, tous comptes confondus :
/// empêche de se servir de l'inscription pour inonder des boîtes mail.
pub const HOURLY_CONFIRMS: u32 = 200;

/// Expéditeur des emails de Ripo.
pub struct Mailer {
    /// Emails d'invitation envoyés aujourd'hui, par professeur : (jour, nombre).
    sent: std::sync::Mutex<std::collections::HashMap<String, (u64, u32)>>,
    transport: Option<AsyncSmtpTransport<Tokio1Executor>>,
    from: Option<Mailbox>,
    /// Adresse du site (liens des emails), `RIPO_WEB_URL`.
    pub web_url: String,
    /// Lien de téléchargement de l'app élève, `RIPO_APP_URL`.
    pub app_url: String,
}

/// # Variable d'environnement non vide
fn var(name: &str) -> Option<String> {
    std::env::var(name)
        .ok()
        .map(|v| v.trim().to_string())
        .filter(|v| !v.is_empty())
}

impl Mailer {
    /// # Expéditeur désactivé (aucun envoi)
    pub fn disabled() -> Mailer {
        Mailer {
            sent: Default::default(),
            transport: None,
            from: None,
            web_url: String::new(),
            app_url: String::new(),
        }
    }

    /// # Construit l'expéditeur depuis l'environnement
    ///
    /// ## Returns
    /// Un expéditeur désactivé si `SMTP_HOST` est vide.
    ///
    /// ## Raises
    /// Panique au démarrage si la configuration est incohérente (mieux qu'un échec silencieux).
    pub fn from_env() -> Mailer {
        let mut m = Mailer::disabled();
        m.web_url = var("RIPO_WEB_URL")
            .unwrap_or_default()
            .trim_end_matches('/')
            .to_string();
        m.app_url = var("RIPO_APP_URL").unwrap_or_default();
        let Some(host) = var("SMTP_HOST") else {
            return m;
        };
        if m.web_url.is_empty() {
            panic!("RIPO_WEB_URL est obligatoire avec SMTP_HOST : les liens des emails pointent vers le site.");
        }
        let security = Security::parse(&var("SMTP_SECURITY").unwrap_or_default())
            .unwrap_or_else(|e| panic!("{e}"));
        let port = match var("SMTP_PORT") {
            Some(p) => p
                .parse()
                .unwrap_or_else(|_| panic!("SMTP_PORT invalide : {p}")),
            None => security.default_port(),
        };
        let from =
            var("SMTP_FROM").unwrap_or_else(|| panic!("SMTP_FROM est obligatoire avec SMTP_HOST"));
        m.from = Some(
            from.parse()
                .unwrap_or_else(|e| panic!("SMTP_FROM invalide ({from}) : {e}")),
        );
        let builder = match security {
            Security::StartTls => AsyncSmtpTransport::<Tokio1Executor>::starttls_relay(&host),
            Security::Tls => AsyncSmtpTransport::<Tokio1Executor>::relay(&host),
            Security::None => Ok(AsyncSmtpTransport::<Tokio1Executor>::builder_dangerous(
                &host,
            )),
        }
        .unwrap_or_else(|e| panic!("SMTP_HOST invalide ({host}) : {e}"));
        let builder = match (var("SMTP_USER"), var("SMTP_PASSWORD")) {
            (Some(user), Some(pass)) => builder.credentials(Credentials::new(user, pass)),
            _ => builder,
        };
        m.transport = Some(builder.port(port).build());
        m
    }

    /// # Réserve des envois d'invitation dans le quota du jour d'un professeur
    ///
    /// ## Returns
    /// Combien des `wanted` emails peuvent partir (0 quand le quota est atteint).
    pub fn reserve(&self, teacher_id: &str, wanted: usize, day: u64) -> usize {
        self.reserve_in(&format!("invite:{teacher_id}"), wanted, day, DAILY_INVITES)
    }

    /// # Réserve un email de confirmation dans le quota global de l'heure
    ///
    /// ## Returns
    /// `false` si [`HOURLY_CONFIRMS`] emails sont déjà partis cette heure-ci.
    pub fn reserve_confirmation(&self, hour: u64) -> bool {
        self.reserve_in("confirm", 1, hour, HOURLY_CONFIRMS) == 1
    }

    /// # Quota générique : `limit` envois par période, par clé
    fn reserve_in(&self, key: &str, wanted: usize, period: u64, limit: u32) -> usize {
        let mut sent = self.sent.lock().unwrap();
        sent.retain(|k, (p, _)| {
            *p == period || !k.starts_with(key.split(':').next().unwrap_or(key))
        });
        let used = sent.entry(key.to_string()).or_insert((period, 0));
        if used.0 != period {
            *used = (period, 0);
        }
        let ok = (limit.saturating_sub(used.1) as usize).min(wanted);
        used.1 += ok as u32;
        ok
    }

    /// # Les emails partent-ils vraiment ?
    pub fn enabled(&self) -> bool {
        self.transport.is_some()
    }

    /// # Envoie un email en tâche de fond
    ///
    /// Ne bloque pas et n'échoue pas : une erreur est seulement journalisée (sans l'adresse).
    pub fn send(self: &std::sync::Arc<Self>, to: &str, mail: Mail) {
        let (Some(_), Some(from)) = (&self.transport, &self.from) else {
            return;
        };
        let msg = match build(from.clone(), to, &mail) {
            Ok(msg) => msg,
            Err(e) => return eprintln!("Email « {} » non construit : {e}", mail.subject),
        };
        let me = self.clone();
        tokio::spawn(async move {
            if let Some(t) = &me.transport {
                if let Err(e) = t.send(msg).await {
                    eprintln!("Email « {} » non envoyé : {e}", mail.subject);
                }
            }
        });
    }

    /// # Envoie un email et attend la réponse du serveur (diagnostic `--test-email`)
    ///
    /// ## Raises
    /// Le message d'erreur SMTP (connexion, TLS, identifiants, adresse refusée…).
    pub async fn send_now(&self, to: &str, mail: Mail) -> Result<(), String> {
        let (Some(t), Some(from)) = (&self.transport, &self.from) else {
            return Err("SMTP non configuré : SMTP_HOST est vide.".into());
        };
        let msg = build(from.clone(), to, &mail)?;
        t.send(msg).await.map(|_| ()).map_err(|e| e.to_string())
    }
}

/// # Email de test envoyé par `ripo-backend --test-email <adresse>`
pub fn test_mail(m: &Mailer) -> Mail {
    Mail {
        subject: "Ripo : test d'envoi".into(),
        body: format!(
            "Ceci est un email de test envoyé par le backend Ripo.\n\n\
             Lien d'exemple vers l'app : {}\nSite (RIPO_WEB_URL) : {}\n",
            app_confirm_link("test"),
            if m.web_url.is_empty() {
                "(vide)"
            } else {
                &m.web_url
            }
        ),
    }
}

/// # Assemble le message (en-têtes encodés par lettre : pas d'injection d'en-tête)
fn build(from: Mailbox, to: &str, mail: &Mail) -> Result<Message, String> {
    let to: Mailbox = to.parse().map_err(|e| format!("adresse invalide : {e}"))?;
    Message::builder()
        .from(from)
        .to(to)
        .subject(one_line(&mail.subject))
        .body(mail.body.clone())
        .map_err(|e| e.to_string())
}

/// # Retire les retours à la ligne et caractères de contrôle d'un texte libre
///
/// ## Example
/// `one_line("2de\r\nB")` → `"2de B"`
pub fn one_line(s: &str) -> String {
    s.chars()
        .map(|c| if c.is_control() { ' ' } else { c })
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

/// # Ligne « lien » si l'adresse est configurée
fn link(label: &str, url: &str) -> String {
    if url.is_empty() {
        String::new()
    } else {
        format!("\n{label} : {url}")
    }
}

/// Lien profond qui ouvre l'écran de confirmation de l'app élève.
pub fn app_confirm_link(token: &str) -> String {
    format!("ripo://app/confirmer?token={token}")
}

/// # Lien de confirmation à mettre dans l'email
///
/// Élève : page relais du site (les messageries rendent rarement `ripo://` cliquable), qui
/// ouvre l'app ; sans `RIPO_WEB_URL`, le lien `ripo://` seul. Professeur : page du site.
pub fn confirm_link(m: &Mailer, teacher: bool, token: &str) -> String {
    match (teacher, m.web_url.is_empty()) {
        (true, _) => format!("{}/confirmer?token={token}", m.web_url),
        (false, false) => format!("{}/app/confirmer?token={token}", m.web_url),
        (false, true) => app_confirm_link(token),
    }
}

/// # Email de bienvenue à la création du compte
///
/// ## Args
/// - `invitations` : invitations de classe qui attendent déjà l'élève.
/// - `token` : jeton de confirmation de l'adresse ; l'email contient alors le lien à ouvrir.
pub fn welcome(
    m: &Mailer,
    first_name: &str,
    teacher: bool,
    invitations: usize,
    token: Option<&str>,
) -> Mail {
    let name = one_line(first_name);
    let confirm = token.map(|t| {
        let mut text = format!(
            "\nPour activer ton compte, ouvre ce lien sur ton téléphone (l'app Ripo s'ouvre) \
             puis connecte-toi :\n{}\n",
            confirm_link(m, teacher, t)
        );
        if teacher {
            text = format!(
                "\nPour activer votre compte, ouvrez ce lien puis connectez-vous :\n{}\n",
                confirm_link(m, teacher, t)
            );
        } else if !m.web_url.is_empty() {
            text += &format!(
                "Si l'app ne s'ouvre pas, ce lien direct : {}\n",
                app_confirm_link(t)
            );
        }
        text + if teacher {
            "Le lien est valable 48 heures. Si vous n'avez pas créé de compte Ripo, ignorez cet email.\n"
        } else {
            "Le lien est valable 48 heures. Si tu n'as pas créé de compte Ripo, ignore cet email.\n"
        }
    });
    let confirm = confirm.unwrap_or_default();
    let body = if teacher {
        format!(
            "Bonjour {name},\n\nVotre compte professeur Ripo est créé.\n{confirm}\n\
             Créez une classe, ajoutez l'adresse de vos élèves : ils reçoivent une invitation \
             à accepter dans l'app Ripo.\n{}\nÀ bientôt,\nRipo\n",
            if token.is_some() {
                String::new()
            } else {
                link("Votre espace", &m.web_url)
            }
        )
    } else {
        let waiting = match invitations {
            0 => "Quand ton professeur t'invitera dans sa classe, l'invitation apparaîtra dans l'onglet Devoirs.".to_string(),
            1 => "Une invitation de classe t'attend déjà dans l'onglet Devoirs : accepte-la pour voir tes devoirs.".to_string(),
            n => format!("{n} invitations de classe t'attendent déjà dans l'onglet Devoirs."),
        };
        format!("Salut {name} !\n\nTon compte Ripo est créé.\n{confirm}\n{waiting}\n\nÀ bientôt,\nRipo\n")
    };
    Mail {
        subject: if token.is_some() {
            "Confirme ton adresse Ripo".into()
        } else {
            "Bienvenue sur Ripo".into()
        },
        body,
    }
}

/// # Email d'invitation dans une classe
///
/// ## Args
/// - `has_account` : l'adresse a déjà un compte (il suffit d'ouvrir l'app).
pub fn class_invitation(
    m: &Mailer,
    teacher: &str,
    class: &str,
    subject: &str,
    has_account: bool,
) -> Mail {
    let (teacher, class, subject) = (one_line(teacher), one_line(class), one_line(subject));
    let how = if has_account {
        "Ouvre l'app Ripo : l'invitation t'attend dans l'onglet Devoirs. Accepte-la pour rejoindre la classe.".to_string()
    } else {
        format!(
            "Installe l'app Ripo et crée ton compte avec cette adresse email, puis accepte l'invitation \
             dans l'onglet Devoirs.{}",
            link("Télécharger l'app", &m.app_url)
        )
    };
    Mail {
        subject: format!("{teacher} t'invite dans la classe {class}"),
        body: format!(
            "Bonjour,\n\n{teacher} t'invite à rejoindre la classe {class} ({subject}) sur Ripo.\n\n{how}\n\n\
             Si tu étais déjà dans une autre classe de {}, accepter t'y fera passer.\n\
             Tu ne connais pas ce professeur ? Refuse l'invitation dans l'app, ou ignore cet email.\n\nRipo\n",
            subject.to_lowercase()
        ),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn mailer() -> Mailer {
        Mailer {
            app_url: "https://ripo.app/apk".into(),
            ..Mailer::disabled()
        }
    }

    #[test]
    fn daily_quota_per_teacher() {
        let m = mailer();
        assert_eq!(m.reserve("t", 200, 1), 200);
        assert_eq!(m.reserve("t", 200, 1), (DAILY_INVITES - 200) as usize);
        assert_eq!(m.reserve("t", 1, 1), 0);
        assert_eq!(
            m.reserve("autre", 5, 1),
            5,
            "quota propre à chaque professeur"
        );
        assert_eq!(m.reserve("t", 1, 2), 1, "nouveau jour, nouveau quota");
    }

    #[test]
    fn hourly_confirmation_quota() {
        let m = mailer();
        for _ in 0..HOURLY_CONFIRMS {
            assert!(m.reserve_confirmation(7));
        }
        assert!(!m.reserve_confirmation(7));
        assert!(m.reserve_confirmation(8), "nouvelle heure");
        assert_eq!(m.reserve("t", 5, 1), 5, "quota des invitations séparé");
    }

    #[test]
    fn security_parse() {
        assert_eq!(Security::parse(""), Ok(Security::StartTls));
        assert_eq!(Security::parse(" TLS "), Ok(Security::Tls));
        assert_eq!(Security::parse("none").map(Security::default_port), Ok(25));
        assert!(Security::parse("plain").is_err());
    }

    #[test]
    fn one_line_strips_header_injection() {
        assert_eq!(one_line("2de\r\nBcc: x@y.fr"), "2de Bcc: x@y.fr");
        assert_eq!(one_line("  a \t b  "), "a b");
    }

    #[test]
    fn invitation_text_depends_on_account() {
        let m = mailer();
        let new = class_invitation(&m, "Mme Martin", "1re C", "Français", false);
        assert_eq!(new.subject, "Mme Martin t'invite dans la classe 1re C");
        assert!(new.body.contains("crée ton compte") && new.body.contains("https://ripo.app/apk"));
        let known = class_invitation(&m, "Mme Martin", "1re C", "Français", true);
        assert!(known.body.contains("Ouvre l'app") && !known.body.contains("apk"));
    }

    #[test]
    fn welcome_mentions_waiting_invitations() {
        let m = mailer();
        assert!(welcome(&m, "Léa", false, 1, None)
            .body
            .contains("Une invitation"));
        assert!(welcome(&m, "Léa", false, 3, None)
            .body
            .contains("3 invitations"));
        assert!(welcome(&m, "Paul", true, 0, None)
            .body
            .contains("compte professeur"));
    }

    #[test]
    fn confirmation_links() {
        let mut m = mailer();
        let mail = welcome(&m, "Léa", false, 0, Some("abc"));
        assert_eq!(mail.subject, "Confirme ton adresse Ripo");
        assert!(mail.body.contains("ripo://app/confirmer?token=abc"));
        m.web_url = "https://ripo.test".into();
        let mail = welcome(&m, "Léa", false, 0, Some("abc"));
        assert!(mail
            .body
            .contains("https://ripo.test/app/confirmer?token=abc"));
        assert!(
            mail.body.contains("ripo://app/confirmer?token=abc"),
            "lien direct en secours"
        );
        let prof = welcome(&m, "Paul", true, 0, Some("abc"));
        assert!(prof.body.contains("https://ripo.test/confirmer?token=abc"));
        assert!(!prof.body.contains("ripo://"));
    }

    #[test]
    fn build_rejects_bad_address_and_sanitizes_subject() {
        let from: Mailbox = "Ripo <no-reply@ripo.app>".parse().unwrap();
        let mail = Mail {
            subject: "a\r\nBcc: evil@x.fr".into(),
            body: "b".into(),
        };
        assert!(build(from.clone(), "pas une adresse", &mail).is_err());
        let msg =
            String::from_utf8(build(from, "lea@ripo.app", &mail).unwrap().formatted()).unwrap();
        assert!(!msg.contains("\nBcc:"));
    }
}
