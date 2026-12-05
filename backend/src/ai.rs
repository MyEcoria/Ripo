//! Appels à l'API Claude (OCR des copies, questions du duel, erreurs de la chasse),
//! avec des solutions de repli locales quand aucune clé n'est configurée.

use rand::seq::{IndexedRandom, SliceRandom};
use rand::Rng;
use serde::Deserialize;
use serde_json::{json, Value};

pub struct Ai {
    key: Option<String>,
    model_ocr: String,
    model_duel: String,
    model_hunt: String,
    http: reqwest::Client,
}

#[derive(Clone, Deserialize)]
pub struct Corruption {
    pub word: String,
    pub wrong: String,
    pub options: Vec<String>,
    pub rule: String,
}

pub struct HuntPlan {
    pub passage: String,
    pub corruptions: Vec<Corruption>,
}

/// Modèle d'une tâche : variable dédiée, sinon ANTHROPIC_MODEL, sinon la valeur par défaut.
fn model(var: &str) -> String {
    [var, "ANTHROPIC_MODEL"]
        .iter()
        .find_map(|v| std::env::var(v).ok().filter(|m| !m.trim().is_empty()))
        .unwrap_or_else(|| "claude-sonnet-5-5".into())
}

/// Client HTTP avec un délai maximal de 60 s par requête.
fn http_client() -> reqwest::Client {
    reqwest::Client::builder()
        .timeout(std::time::Duration::from_secs(60))
        .build()
        .unwrap_or_default()
}

/// Message renvoyé au client quand l'API échoue ; le détail reste dans les journaux du serveur.
const AI_FAILED: &str = "Le service d'IA a échoué, réessaie.";

/// Journalise le détail d'une erreur d'IA et renvoie le message générique.
fn ai_failed(detail: &str) -> String {
    eprintln!("Erreur IA : {detail}");
    AI_FAILED.to_string()
}

/// Texte de la réponse : tous les blocs « text » mis bout à bout.
/// Le modèle peut commencer par un bloc « thinking » : lire seulement le premier bloc renvoyait une chaîne vide.
fn response_text(v: &Value) -> String {
    v["content"]
        .as_array()
        .map(|blocks| {
            blocks
                .iter()
                .filter(|b| b["type"] == "text")
                .filter_map(|b| b["text"].as_str())
                .collect::<Vec<_>>()
                .join("")
        })
        .unwrap_or_default()
}

/// Retire la mise en forme Markdown que le modèle ajoute parfois (gras, titres),
/// pour que la copie affichée dans les jeux ne contienne pas d'astérisques.
fn plain_text(text: &str) -> String {
    text.lines()
        .map(|l| l.trim_start_matches('#').trim_start().replace("**", "").replace("__", ""))
        .collect::<Vec<_>>()
        .join("\n")
}

impl Ai {
    pub fn from_env() -> Ai {
        Ai {
            key: std::env::var("ANTHROPIC_API_KEY")
                .ok()
                .filter(|k| !k.is_empty()),
            model_ocr: model("ANTHROPIC_MODEL_OCR"),
            model_duel: model("ANTHROPIC_MODEL_DUEL"),
            model_hunt: model("ANTHROPIC_MODEL_HUNT"),
            http: http_client(),
        }
    }

    pub fn describe(&self) -> String {
        format!(
            "ocr={} duel={} chasse={}",
            self.model_ocr, self.model_duel, self.model_hunt
        )
    }

    pub fn enabled(&self) -> bool {
        self.key.is_some()
    }

    async fn ask(
        &self,
        model: &str,
        system: &str,
        content: Value,
        max_tokens: u32,
    ) -> Result<String, String> {
        let key = self.key.as_ref().ok_or("ANTHROPIC_API_KEY manquante")?;
        let body = json!({
            "model": model,
            "max_tokens": max_tokens,
            "system": system,
            "messages": [{ "role": "user", "content": content }],
        });
        let res = self
            .http
            .post("https://api.anthropic.com/v1/messages")
            .header("x-api-key", key)
            .header("anthropic-version", "2023-06-01")
            .json(&body)
            .send()
            .await
            .map_err(|e| ai_failed(&e.to_string()))?;
        let status = res.status();
        let v: Value = res.json().await.map_err(|e| ai_failed(&e.to_string()))?;
        if !status.is_success() {
            return Err(ai_failed(&format!("API {status}: {v}")));
        }
        Ok(response_text(&v))
    }

    /// Transcrit une page manuscrite ou imprimée (data URL base64).
    pub async fn ocr(&self, data_url: &str) -> Result<String, String> {
        if !self.enabled() {
            return Err("La reconnaissance de texte n'est pas configurée sur le serveur (ANTHROPIC_API_KEY).".into());
        }
        let (meta, data) = data_url.split_once(',').ok_or("Image invalide")?;
        let media = meta
            .trim_start_matches("data:")
            .split(';')
            .next()
            .filter(|m| m.starts_with("image/"))
            .ok_or("Format d'image invalide")?;
        let content = json!([
            { "type": "image", "source": { "type": "base64", "media_type": media, "data": data } },
            { "type": "text", "text": "Transcris fidèlement le texte de cette page de copie, sans corriger les fautes, sans commentaire, en texte brut sans mise en forme (pas de Markdown). Si la page est vide, réponds par une chaîne vide." }
        ]);
        self.ask(
            &self.model_ocr,
            "Tu es un moteur de reconnaissance de texte. Tu réponds uniquement par la transcription.",
            content,
            2000,
        )
        .await
        .map(|t| plain_text(&t))
    }

    /// Deux questions : le défi, puis la contre-attaque.
    pub async fn duel_questions(&self, title: &str, text: &str) -> Vec<String> {
        if self.enabled() {
            let prompt = format!(
                "Sujet du devoir : {title}\n\nCopie de l'élève :\n{text}\n\n\
                 Écris deux questions en français, adressées à l'élève (tutoiement), qui vérifient qu'il a lui-même écrit cette copie :\n\
                 1) une question précise sur un argument ou une phrase qu'il a écrit (pourquoi, exemple précis) ;\n\
                 2) une contre-attaque : une objection à son idée à laquelle il doit répondre.\n\
                 Cite un court passage de sa copie dans chaque question. Réponds uniquement en JSON : {{\"questions\":[\"...\",\"...\"]}}"
            );
            if let Ok(r) = self
                .ask(
                    &self.model_duel,
                    "Tu es un professeur exigeant et bienveillant.",
                    json!(prompt),
                    600,
                )
                .await
            {
                if let Some(v) = parse_json(&r) {
                    let qs: Vec<String> = v["questions"]
                        .as_array()
                        .map(|a| {
                            a.iter()
                                .filter_map(|q| q.as_str().map(String::from))
                                .collect()
                        })
                        .unwrap_or_default();
                    if qs.len() >= 2 {
                        return qs.into_iter().take(2).collect();
                    }
                }
            }
        }
        fallback_questions(text)
    }

    /// Un extrait de la copie où l'on glisse 3 fautes.
    pub async fn hunt_plan(&self, text: &str) -> HuntPlan {
        if self.enabled() {
            let prompt = format!(
                "Copie de l'élève :\n{text}\n\n\
                 Choisis un extrait de 30 à 45 mots, recopié mot pour mot dans la copie. Choisis 3 mots de cet extrait \
                 (loin les uns des autres) que l'on peut remplacer par une version fausse plausible (accord, conjugaison, \
                 homophone, orthographe). Pour chaque mot : \"word\" = le mot exact de l'extrait (sans ponctuation), \
                 \"wrong\" = la version fausse, \"options\" = 3 formes dont la bonne (word), \"rule\" = la règle en une phrase.\n\
                 Réponds uniquement en JSON : {{\"passage\":\"...\",\"errors\":[{{\"word\":\"\",\"wrong\":\"\",\"options\":[\"\",\"\",\"\"],\"rule\":\"\"}}]}}"
            );
            if let Ok(r) = self
                .ask(
                    &self.model_hunt,
                    "Tu es un correcteur de français.",
                    json!(prompt),
                    900,
                )
                .await
            {
                if let Some(v) = parse_json(&r) {
                    let passage = v["passage"].as_str().unwrap_or("").to_string();
                    let errs: Vec<Corruption> =
                        serde_json::from_value(v["errors"].clone()).unwrap_or_default();
                    if errs.len() == 3 && passage.split_whitespace().count() >= 15 {
                        return HuntPlan {
                            passage,
                            corruptions: errs,
                        };
                    }
                }
            }
        }
        fallback_hunt(text)
    }
}

fn parse_json(s: &str) -> Option<Value> {
    let start = s.find('{')?;
    let end = s.rfind('}')?;
    serde_json::from_str(&s[start..=end]).ok()
}

pub fn sentences(text: &str) -> Vec<String> {
    text.split(['.', '!', '?', '\n'])
        .map(|s| s.trim().to_string())
        .filter(|s| s.split_whitespace().count() >= 5)
        .collect()
}

fn clip(s: &str, max: usize) -> String {
    let w: Vec<&str> = s.split_whitespace().collect();
    if w.len() <= max {
        s.to_string()
    } else {
        format!("{}…", w[..max].join(" "))
    }
}

fn fallback_questions(text: &str) -> Vec<String> {
    let ss = sentences(text);
    let mut rng = rand::rng();
    let first = ss
        .choose(&mut rng)
        .cloned()
        .unwrap_or_else(|| clip(text, 18));
    let second = ss
        .iter()
        .filter(|s| **s != first)
        .collect::<Vec<_>>()
        .choose(&mut rng)
        .map(|s| s.to_string())
        .unwrap_or_else(|| first.clone());
    vec![
        format!(
            "Tu écris : « {} ». Pourquoi ? Donne un exemple précis.",
            clip(&first, 22)
        ),
        format!(
            "Plus loin, tu écris : « {} ». Quelqu'un te répond le contraire. Que lui réponds-tu ?",
            clip(&second, 22)
        ),
    ]
}

pub fn strip_punct(w: &str) -> (&str, &str) {
    let core = w.trim_end_matches(|c: char| !c.is_alphanumeric());
    (core, &w[core.len()..])
}

fn swap_letters(word: &str, rng: &mut impl Rng) -> String {
    let mut c: Vec<char> = word.chars().collect();
    let spots: Vec<usize> = (1..c.len().saturating_sub(2))
        .filter(|&i| c[i] != c[i + 1])
        .collect();
    if let Some(&i) = spots.choose(rng) {
        c.swap(i, i + 1);
    }
    c.into_iter().collect()
}

pub fn fallback_hunt(text: &str) -> HuntPlan {
    let mut rng = rand::rng();
    let words: Vec<&str> = text.split_whitespace().collect();
    let len = words.len().min(40);
    let start = if words.len() > 40 {
        rng.random_range(0..=words.len() - 40)
    } else {
        0
    };
    let passage = words[start..start + len].join(" ");
    let mut candidates: Vec<usize> = (0..len)
        .filter(|&i| {
            let w = strip_punct(words[start + i]).0;
            w.chars().count() >= 5 && swap_letters(w, &mut rand::rng()) != w
        })
        .collect();
    candidates.shuffle(&mut rng);
    let mut chosen: Vec<usize> = vec![];
    for i in candidates {
        if chosen.iter().all(|&j| (i as i64 - j as i64).abs() >= 4) {
            chosen.push(i);
        }
        if chosen.len() == 3 {
            break;
        }
    }
    let corruptions = chosen
        .into_iter()
        .map(|i| {
            let word = strip_punct(words[start + i]).0.to_string();
            let wrong = swap_letters(&word, &mut rng);
            let mut options = vec![word.clone(), wrong.clone(), swap_letters(&word, &mut rng)];
            options.dedup();
            options.shuffle(&mut rng);
            Corruption {
                word,
                wrong,
                options,
                rule: "Vérifie l'orthographe de ce mot.".into(),
            }
        })
        .collect();
    HuntPlan {
        passage,
        corruptions,
    }
}

/// Mots de plus de 3 lettres, en minuscules, pour comparer une réponse à la copie.
pub fn content_words(s: &str) -> Vec<String> {
    s.split(|c: char| !c.is_alphanumeric())
        .map(|w| w.to_lowercase())
        .filter(|w| w.chars().count() > 3)
        .collect()
}

/// Score 0..1 d'une réplique : longueur, reprise du vocabulaire de la copie, rapidité.
/// C'est un signal, pas une preuve.
pub fn score_answer(answer: &str, copy: &str, secs: u32, limit: u32) -> f32 {
    let words = content_words(answer);
    let copy_words: std::collections::HashSet<String> = content_words(copy).into_iter().collect();
    let length = (answer.split_whitespace().count() as f32 / 25.0).min(1.0);
    let overlap = if words.is_empty() {
        0.0
    } else {
        words.iter().filter(|w| copy_words.contains(*w)).count() as f32 / words.len() as f32
    };
    let speed = if secs <= limit { 1.0 } else { 0.0 };
    0.4 * length + 0.4 * (overlap / 0.35).min(1.0) + 0.2 * speed
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn plain_text_strips_markdown() {
        assert_eq!(
            plain_text("**Le travail rend-il libre ?**\n## I. Contrainte\nOn associe __souvent__ le travail"),
            "Le travail rend-il libre ?\nI. Contrainte\nOn associe souvent le travail"
        );
        assert_eq!(plain_text("Texte sans mise en forme : 3 * 4"), "Texte sans mise en forme : 3 * 4");
    }

    #[test]
    fn response_text_skips_thinking_blocks() {
        let v = json!({ "content": [
            { "type": "thinking", "thinking": "" },
            { "type": "text", "text": "Le travail " },
            { "type": "text", "text": "rend-il libre ?" }
        ]});
        assert_eq!(response_text(&v), "Le travail rend-il libre ?");
    }

    #[test]
    fn response_text_handles_plain_and_missing_content() {
        assert_eq!(response_text(&json!({ "content": [{ "type": "text", "text": "ok" }] })), "ok");
        assert_eq!(response_text(&json!({})), "");
    }

    #[test]
    fn sentences_split_on_all_terminators() {
        let t =
            "un deux trois quatre cinq. six sept huit neuf dix! a b c d e? f g h i j\nk l m n o";
        assert_eq!(sentences(t).len(), 5);
    }

    #[test]
    fn sentences_drop_short_parts() {
        assert_eq!(
            sentences("Trop court. Encore. un deux trois quatre cinq"),
            vec!["un deux trois quatre cinq"]
        );
    }

    #[test]
    fn ai_failed_hides_detail() {
        let msg = ai_failed("API 401: {\"secret\":\"x\"}");
        assert_eq!(msg, AI_FAILED);
        assert!(!msg.contains("401"));
    }
}
