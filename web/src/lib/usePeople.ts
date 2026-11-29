"use client";
import { onValue, ref } from "firebase/database";
import { useEffect, useState } from "react";
import { fb } from "./firebaseClient";
import { computeSpeedKmh } from "./transit";

export interface Person {
  uid: string;
  nome: string;
  lat?: number;
  lng?: number;
  ts?: number;
  acc?: number;
  speedKmh?: number;
}

const SEM_POSICAO = { lat: undefined, lng: undefined, ts: undefined, acc: undefined, speedKmh: undefined };

/**
 * Pessoas que compartilham comigo + última posição, em tempo real.
 * Usa o login do próprio usuário: as REGRAS do banco decidem o que ele pode ler.
 * Se a pessoa pausa/me remove, a leitura é negada; tentamos de novo a cada 6 s.
 */
export function usePeople(myUid: string) {
  const [people, setPeople] = useState<Record<string, Person>>({});
  const [offsetMs, setOffsetMs] = useState(0);

  useEffect(() => {
    const { db } = fb();
    const tracked = new Map<string, () => void>();

    const patch = (uid: string, p: Partial<Person>) =>
      setPeople((prev) => ({ ...prev, [uid]: { ...(prev[uid] ?? { uid, nome: "Familiar" }), ...p } }));

    function track(owner: string): () => void {
      let stopped = false;
      let timer: ReturnType<typeof setTimeout> | undefined;
      let unsubLoc: (() => void) | undefined;
      let prevFix: { lat: number; lng: number; ts: number } | null = null;

      const listen = () => {
        unsubLoc = onValue(
          ref(db, `locations/${owner}`),
          (snap) => {
            const v = snap.val();
            if (v && typeof v.lat === "number" && typeof v.lng === "number" && typeof v.ts === "number") {
              const currFix = { lat: v.lat, lng: v.lng, ts: v.ts };
              const speed = prevFix && currFix.ts !== prevFix.ts ? computeSpeedKmh(prevFix, currFix) : null;
              prevFix = currFix;
              patch(owner, {
                lat: v.lat,
                lng: v.lng,
                ts: v.ts,
                acc: typeof v.acc === "number" ? v.acc : undefined,
                ...(speed !== null ? { speedKmh: speed } : {}),
              });
            } else {
              prevFix = null;
              patch(owner, SEM_POSICAO);
            }
          },
          () => {
            prevFix = null;
            patch(owner, SEM_POSICAO);
            if (!stopped) timer = setTimeout(listen, 6000);
          },
        );
      };
      listen();

      const unsubName = onValue(
        ref(db, `users/${owner}/nome`),
        (s) => {
          if (typeof s.val() === "string") patch(owner, { nome: s.val() });
        },
        () => {},
      );
      return () => {
        stopped = true;
        if (timer) clearTimeout(timer);
        unsubLoc?.();
        unsubName();
      };
    }

    const unsubOffset = onValue(ref(db, ".info/serverTimeOffset"), (s) => {
      if (typeof s.val() === "number") setOffsetMs(s.val());
    });

    const unsubOwners = onValue(
      ref(db, `shared_with_me/${myUid}`),
      (snap) => {
        const owners = new Set(Object.keys(snap.val() ?? {}));
        for (const [o, stop] of Array.from(tracked)) {
          if (!owners.has(o)) {
            stop();
            tracked.delete(o);
            setPeople((prev) => {
              const { [o]: _removida, ...rest } = prev;
              return rest;
            });
          }
        }
        owners.forEach((o) => {
          if (!tracked.has(o)) tracked.set(o, track(o));
        });
      },
      () => {},
    );

    return () => {
      unsubOffset();
      unsubOwners();
      tracked.forEach((stop) => stop());
      tracked.clear();
    };
  }, [myUid]);

  return { people, offsetMs };
}
