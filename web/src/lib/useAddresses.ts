"use client";
import { useEffect, useRef, useState } from "react";
import { coordCacheKey, fetchStreetAddress } from "./transit";
import type { Person } from "./usePeople";

/** Resolve e mantém em memória o endereço de rua mais recente de cada pessoa visível. */
export function useAddresses(people: Person[]): Record<string, string> {
  const [addresses, setAddresses] = useState<Record<string, string>>({});
  const lastKeyByUid = useRef<Record<string, string>>({});

  const signature = people
    .filter((p) => p.lat !== undefined && p.lng !== undefined)
    .map((p) => `${p.uid}:${coordCacheKey(p.lat!, p.lng!)}`)
    .sort()
    .join("|");

  useEffect(() => {
    let active = true;

    for (const p of people) {
      if (p.lat === undefined || p.lng === undefined) continue;
      const gridKey = coordCacheKey(p.lat, p.lng);
      if (lastKeyByUid.current[p.uid] === gridKey) continue;
      lastKeyByUid.current[p.uid] = gridKey;

      const lat = p.lat;
      const lng = p.lng;
      const uid = p.uid;

      fetchStreetAddress(lat, lng).then((addr) => {
        if (!active || !addr) return;
        setAddresses((prev) => (prev[uid] === addr ? prev : { ...prev, [uid]: addr }));
      });
    }

    return () => {
      active = false;
    };
    // `signature` já captura mudanças na grade (~55 m) das pessoas com posição.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [signature]);

  return addresses;
}
