import { useRef, useState, type ChangeEvent } from "react";
import { Link, useParams } from "react-router-dom";
import { post } from "../api";
import { Back, Phone } from "../ui";

interface Page { image?: string; text?: string }

/** Réduit la photo (JPEG, 1600 px max) pour ne pas envoyer 8 Mo par page. */
function shrink(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    const url = URL.createObjectURL(file);
    img.onload = () => {
      const k = Math.min(1, 1600 / Math.max(img.width, img.height));
      const c = document.createElement("canvas");
      c.width = Math.round(img.width * k);
      c.height = Math.round(img.height * k);
      c.getContext("2d")!.drawImage(img, 0, 0, c.width, c.height);
      URL.revokeObjectURL(url);
      resolve(c.toDataURL("image/jpeg", 0.85));
    };
    img.onerror = () => reject(new Error("Photo illisible"));
    img.src = url;
  });
}

export default function Photos() {
  const { id } = useParams();
  const file = useRef<HTMLInputElement>(null);
  const [pages, setPages] = useState<Page[]>([]);
  const [view, setView] = useState(0);
  const [sending, setSending] = useState(false);
  const [sent, setSent] = useState(false);
  const [error, setError] = useState("");
  const [manual, setManual] = useState(false);

  const add = async (e: ChangeEvent<HTMLInputElement>) => {
    const f = e.target.files?.[0];
    e.target.value = "";
    if (!f || pages.length >= 8) return;
    try {
      const image = await shrink(f);
      setPages([...pages, { image }]);
      setView(pages.length);
      setError("");
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const remove = () => {
    setPages(pages.filter((_, i) => i !== view));
    setView(Math.max(0, view - 1));
  };

  /** Après un échec de lecture, retire les photos pour ne garder que les pages saisies à la main. */
  const dropPhotos = () => {
    setPages(pages.filter((p) => p.image === undefined));
    setView(0);
    setError("");
  };

  /** Ajoute une page à saisir à la main, dans la limite de 8 pages. */
  const addText = () => {
    if (pages.length >= 8) return;
    setPages([...pages, { text: "" }]);
    setView(pages.length);
  };

  const send = async () => {
    setSending(true);
    setError("");
    try {
      await post(`/assignments/${id}/submission`, { pages });
      setSent(true);
    } catch (err) {
      setError((err as Error).message);
      setManual(true);
    } finally {
      setSending(false);
    }
  };

  const current = pages[view];
  return (
    <Phone tone="dark" page="duo mainfirst">
      <div className="pg-head col" style={{ gap: 6 }}>
      <div className="row">
        <Back to="/eleve" light />
        <h1 style={{ fontSize: 24 }}>Montre ta copie</h1>
      </div>
      <p className="muted" style={{ margin: 0, color: "#d9d4f5" }}>Une photo par page, bien à plat et bien éclairée.</p>
      </div>
      <section className="pg-main">
      <div className="paper" style={{ minHeight: 280 }}>
        <div>
          {current?.image ? <img src={current.image} alt={`Page ${view + 1}`} /> : current?.text !== undefined ? (
            <textarea aria-label={`Texte de la page ${view + 1}`} value={current.text} onChange={(e) => setPages(pages.map((p, i) => (i === view ? { text: e.target.value } : p)))} placeholder="Recopie ici le texte de ta page." style={{ width: "100%", height: "100%", minHeight: 220, border: "none", background: "transparent", font: "inherit", color: "inherit", lineHeight: "30px" }} />
          ) : (
            <div style={{ fontWeight: 700, background: "none" }}>Les pages que tu photographies apparaissent ici.</div>
          )}
        </div>
      </div>
      </section>
      <aside className="pg-side">
      <div className="thumbs">
        {pages.map((_, i) => (
          <button key={i} className={`thumb ${i === view ? "on" : ""}`} aria-label={`Voir la page ${i + 1}`} aria-pressed={i === view} onClick={() => setView(i)}>{i + 1}</button>
        ))}
        {pages.length > 0 && !sent && <button className="link" style={{ marginLeft: "auto", flex: "none" }} onClick={remove}>Supprimer la page</button>}
      </div>
      {!sent ? (
        <div className="col center">
          <input ref={file} type="file" accept="image/*" capture="environment" hidden onChange={add} />
          <button className="shutter" aria-label="Prendre une photo de la page" onClick={() => file.current?.click()} />
          <div className="muted" style={{ color: "#d9d4f5" }} aria-live="polite">
            {pages.length === 0 ? "Touche le bouton pour la page 1" : pages.length < 8 ? "Touche à nouveau pour ajouter une page" : "8 pages au maximum"}
          </div>
          {manual && pages.length < 8 && (
            <button className="link" onClick={addText}>
              Saisir le texte d’une page à la main
            </button>
          )}
          {manual && pages.some((p) => p.image) && (
            <button className="link" onClick={dropPhotos}>
              Retirer les photos illisibles
            </button>
          )}
          <div className="err" aria-live="polite">{error}</div>
          <button className="btn" style={{ alignSelf: "stretch", minHeight: 54, borderRadius: 18, fontSize: 17, background: pages.length ? "var(--yellow)" : "#a9a4c4", border: "none" }} disabled={!pages.length || sending} onClick={send}>
            {sending ? "Lecture de ta copie…" : pages.length === 0 ? "Aucune page pour l’instant" : `Envoyer ma copie (${pages.length} page${pages.length > 1 ? "s" : ""})`}
          </button>
        </div>
      ) : (
        <div className="col">
          <div style={{ fontWeight: 700, fontSize: 17, textAlign: "center" }}>Copie envoyée ! Tes jeux sont débloqués.</div>
          <Link className="btn yellow" to={`/eleve/devoir/${id}/jeux`}>Jouer maintenant</Link>
          <Link className="btn" to="/eleve">Plus tard</Link>
        </div>
      )}
      </aside>
    </Phone>
  );
}
