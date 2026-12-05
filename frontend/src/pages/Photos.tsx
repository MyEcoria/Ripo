import { useEffect, useRef, useState, type ChangeEvent } from "react";
import { Link, useParams } from "react-router-dom";
import { post } from "../api";
import { toJpeg, useCamera } from "../camera";
import { Back, Phone } from "../ui";

interface Page { image?: string; text?: string }

const MAX_PAGES = 8;
const SNAP_MS = 700;

/** Retour de capture : la photo reste figée un instant, avec un flash et une vibration. */
function useSnap() {
  const [snap, setSnap] = useState<{ image: string; n: number } | null>(null);
  useEffect(() => {
    if (!snap) return;
    const t = setTimeout(() => setSnap(null), SNAP_MS);
    return () => clearTimeout(t);
  }, [snap]);
  const show = (image: string, n: number) => {
    navigator.vibrate?.(40);
    setSnap({ image, n });
  };
  return { snap, show };
}

/** Lit une photo choisie dans la galerie et la réduit (JPEG, 1600 px max). */
function shrink(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const img = new Image();
    const url = URL.createObjectURL(file);
    img.onload = () => {
      URL.revokeObjectURL(url);
      resolve(toJpeg(img, img.width, img.height));
    };
    img.onerror = () => reject(new Error("Photo illisible"));
    img.src = url;
  });
}

/** Consigne sous le bouton, selon l'état de la caméra et le nombre de pages. */
function hint(count: number, live: boolean): string {
  if (count >= MAX_PAGES) return "8 pages au maximum";
  if (!live) return count === 0 ? "Touche le bouton pour choisir la photo de la page 1" : "Touche à nouveau pour ajouter une page";
  return count === 0 ? "Cadre la page 1 et touche le bouton" : `Cadre la page ${count + 1} et touche le bouton`;
}

export default function Photos() {
  const { id } = useParams();
  const file = useRef<HTMLInputElement>(null);
  const [pages, setPages] = useState<Page[]>([]);
  const [view, setView] = useState<number | "cam">("cam");
  const [sending, setSending] = useState(false);
  const [sent, setSent] = useState(false);
  const [error, setError] = useState("");
  const [manual, setManual] = useState(false);
  const cam = useCamera(!sent);
  const live = cam.status === "live";
  const { snap, show } = useSnap();

  const addImage = (image: string) => {
    if (pages.length >= MAX_PAGES) return;
    setPages((p) => [...p, { image }]);
    setError("");
  };

  const pick = async (e: ChangeEvent<HTMLInputElement>) => {
    const f = e.target.files?.[0];
    e.target.value = "";
    if (!f) return;
    try {
      addImage(await shrink(f));
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const shoot = () => {
    if (pages.length >= MAX_PAGES) return;
    if (view !== "cam") return setView("cam");
    const image = cam.capture();
    if (!image) return file.current?.click();
    addImage(image);
    show(image, pages.length + 1);
  };

  const remove = () => {
    if (view === "cam") return;
    setPages(pages.filter((_, i) => i !== view));
    setView("cam");
  };

  /** Après un échec de lecture, retire les photos pour ne garder que les pages saisies à la main. */
  const dropPhotos = () => {
    const kept = pages.filter((p) => p.image === undefined);
    setPages(kept);
    setView(kept.length ? 0 : "cam");
    setError("");
  };

  /** Ajoute une page à saisir à la main, dans la limite de 8 pages. */
  const addText = () => {
    if (pages.length >= MAX_PAGES) return;
    setPages([...pages, { text: "" }]);
    setView(pages.length);
  };

  const send = async () => {
    setSending(true);
    setError("");
    try {
      await post(`/assignments/${id}/submission`, { pages });
      setSent(true);
      setView(0);
    } catch (err) {
      setError((err as Error).message);
      setManual(true);
    } finally {
      setSending(false);
    }
  };

  const current = view === "cam" ? undefined : pages[view];
  const showCam = view === "cam" && !sent;
  return (
    <Phone tone="dark" page="duo mainfirst fit">
      <div className="pg-head col" style={{ gap: 6 }}>
      <div className="row">
        <Back to="/eleve" light />
        <h1 style={{ fontSize: 24 }}>Montre ta copie</h1>
      </div>
      <p className="muted" style={{ margin: 0, color: "#d9d4f5" }}>Une photo par page, bien à plat et bien éclairée.</p>
      </div>
      <section className="pg-main">
      <div className="paper" style={{ minHeight: 280 }}>
        <video ref={cam.video} className="cam" autoPlay playsInline muted hidden={!showCam || !live} aria-label="Image de la caméra" />
        {showCam && snap && (
          <>
            <img key={snap.n} className="cam shot snap" src={snap.image} alt="" />
            <div key={`f${snap.n}`} className="flash" aria-hidden="true" />
          </>
        )}
        {showCam && !live && (
          <div className="cam-msg">{cam.status === "starting" ? "Ouverture de la caméra…" : "Caméra indisponible : autorise-la dans ton navigateur, ou choisis une photo avec le bouton."}</div>
        )}
        {!showCam && current?.image && <img className="cam shot" src={current.image} alt={`Page ${(view as number) + 1}`} />}
        {!showCam && !current?.image && (
          <div>
            {current?.text !== undefined ? (
              <textarea aria-label={`Texte de la page ${(view as number) + 1}`} value={current.text} onChange={(e) => setPages(pages.map((p, i) => (i === view ? { text: e.target.value } : p)))} placeholder="Recopie ici le texte de ta page." style={{ width: "100%", height: "100%", minHeight: 220, border: "none", background: "transparent", font: "inherit", color: "inherit", lineHeight: "30px" }} />
            ) : (
              <div style={{ fontWeight: 700, background: "none" }}>Les pages que tu photographies apparaissent ici.</div>
            )}
          </div>
        )}
      </div>
      </section>
      <aside className="pg-side">
      <div className="thumbs">
        {!sent && <button className={`thumb ${view === "cam" ? "on" : ""}`} aria-label="Revenir à la caméra" aria-pressed={view === "cam"} onClick={() => setView("cam")}>+</button>}
        {pages.map((_, i) => (
          <button key={i} className={`thumb ${i === view ? "on" : ""} ${snap && snap.n === i + 1 ? "new" : ""}`} aria-label={`Voir la page ${i + 1}`} aria-pressed={i === view} onClick={() => setView(i)}>{i + 1}</button>
        ))}
        {view !== "cam" && !sent && <button className="link" style={{ marginLeft: "auto", flex: "none" }} onClick={remove}>Supprimer la page</button>}
      </div>
      {!sent ? (
        <div className="col center">
          <input ref={file} type="file" accept="image/*" capture="environment" hidden onChange={pick} />
          <button className="shutter" aria-label={view === "cam" ? "Prendre une photo de la page" : "Revenir à la caméra"} onClick={shoot} disabled={pages.length >= MAX_PAGES} />
          <div className="muted" style={{ color: snap ? "var(--yellow)" : "#d9d4f5", fontWeight: snap ? 700 : undefined }} aria-live="polite">{snap ? `Page ${snap.n} prise !` : hint(pages.length, live)}</div>
          {manual && pages.length < MAX_PAGES && (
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
