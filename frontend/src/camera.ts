import { useEffect, useRef, useState } from "react";

export type CamStatus = "starting" | "live" | "off";

const MAX_SIDE = 1600;

/** Dessine une image ou une vidéo réduite (1600 px max) et la rend en JPEG. */
export function toJpeg(src: CanvasImageSource, width: number, height: number): string {
  const k = Math.min(1, MAX_SIDE / Math.max(width, height));
  const c = document.createElement("canvas");
  c.width = Math.round(width * k);
  c.height = Math.round(height * k);
  c.getContext("2d")!.drawImage(src, 0, 0, c.width, c.height);
  return c.toDataURL("image/jpeg", 0.85);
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
    return toJpeg(v, v.videoWidth, v.videoHeight);
  };

  return { video, status, capture };
}
