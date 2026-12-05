import { useEffect, useRef, useState } from "react";

export type CamStatus = "starting" | "live" | "off";

const MAX_SIDE = 1600;

/** Dessine la zone (sx, sy, width, height) d'une image ou d'une vidéo, réduite à 1600 px max, en JPEG. */
export function toJpeg(src: CanvasImageSource, width: number, height: number, sx = 0, sy = 0): string {
  const k = Math.min(1, MAX_SIDE / Math.max(width, height));
  const c = document.createElement("canvas");
  c.width = Math.round(width * k);
  c.height = Math.round(height * k);
  c.getContext("2d")!.drawImage(src, sx, sy, width, height, 0, 0, c.width, c.height);
  return c.toDataURL("image/jpeg", 0.85);
}

/**
 * Zone de la vidéo réellement visible à l'écran : l'aperçu est recadré au centre
 * (object-fit: cover), la photo garde donc exactement ce que l'élève voyait.
 */
function visibleArea(v: HTMLVideoElement) {
  const vw = v.videoWidth, vh = v.videoHeight;
  const box = v.clientWidth / v.clientHeight || vw / vh;
  if (vw / vh > box) {
    const w = vh * box;
    return { sx: (vw - w) / 2, sy: 0, w, h: vh };
  }
  const h = vw / box;
  return { sx: 0, sy: (vh - h) / 2, w: vw, h };
}

/** Coupe la caméra (le voyant s'éteint). */
function stop(stream: MediaStream) {
  stream.getTracks().forEach((t) => t.stop());
}

/**
 * Ouvre la caméra arrière tant que `on` est vrai : le navigateur demande
 * l'autorisation dès l'arrivée sur la page. `status` vaut "off" si la caméra
 * est refusée ou absente : la page propose alors de choisir une photo.
 */
export function useCamera(on: boolean) {
  const video = useRef<HTMLVideoElement>(null);
  const [status, setStatus] = useState<CamStatus>("starting");

  useEffect(() => {
    if (!on) return;
    if (!navigator.mediaDevices?.getUserMedia) {
      setStatus("off");
      return;
    }
    let stream: MediaStream | null = null;
    let closed = false;
    setStatus("starting");
    navigator.mediaDevices
      .getUserMedia({ audio: false, video: { facingMode: { ideal: "environment" }, width: { ideal: 1920 }, height: { ideal: 1080 } } })
      .then((s) => {
        if (closed) return stop(s);
        stream = s;
        if (video.current) video.current.srcObject = s;
        setStatus("live");
      })
      .catch(() => !closed && setStatus("off"));
    return () => {
      closed = true;
      if (stream) stop(stream);
    };
  }, [on]);

  /** Prend la photo de ce que montre la caméra, ou null si elle n'est pas prête. */
  const capture = (): string | null => {
    const v = video.current;
    if (status !== "live" || !v || !v.videoWidth) return null;
    const a = visibleArea(v);
    return toJpeg(v, a.w, a.h, a.sx, a.sy);
  };

  return { video, status, capture };
}
