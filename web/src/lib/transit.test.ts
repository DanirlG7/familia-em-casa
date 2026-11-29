import { describe, expect, it } from "vitest";
import {
  computeSpeedKmh,
  coordCacheKey,
  formatNominatimAddress,
  formatTomTomAddress,
  haversineMeters,
  parseOverpassBusStops,
} from "./transit";

describe("transit helpers", () => {
  it("coordCacheKey arredonda em grade ~55 m", () => {
    expect(coordCacheKey(-15.6014, -56.0979)).toBe("-31203,-112196");
    expect(coordCacheKey(-15.60141, -56.09791)).toBe("-31203,-112196");
  });

  it("formatTomTomAddress formata rua, numero e bairro", () => {
    const sample = {
      addresses: [
        {
          address: {
            streetNameAndNumber: "Rua Treze de Junho, 483",
            municipalitySubdivision: "Centro Sul",
            municipality: "Cuiabá",
            freeformAddress: "Rua Treze de Junho, 483, Cuiabá",
          },
        },
      ],
    };
    expect(formatTomTomAddress(sample)).toBe("Rua Treze de Junho, 483 — Centro Sul");
    expect(formatTomTomAddress({ addresses: [] })).toBeNull();
    expect(formatTomTomAddress(null)).toBeNull();
  });

  it("formatNominatimAddress formata resposta OSM", () => {
    const sample = {
      address: {
        road: "Avenida Historiador Rubens de Mendonça",
        house_number: "1000",
        suburb: "Bosque da Saúde",
        city: "Cuiabá",
      },
    };
    expect(formatNominatimAddress(sample)).toBe("Avenida Historiador Rubens de Mendonça, 1000 — Bosque da Saúde");
    expect(formatNominatimAddress({})).toBeNull();
  });

  it("haversineMeters calcula distância coerente", () => {
    const d = haversineMeters(-15.6014, -56.0979, -15.6014, -56.0979);
    expect(d).toBe(0);
    const d2 = haversineMeters(-15.6014, -56.0979, -15.5914, -56.0979);
    expect(d2).toBeGreaterThan(1000);
    expect(d2).toBeLessThan(1200);
  });

  it("computeSpeedKmh valida jitter, intervalos e saltos de GPS", () => {
    const base = { lat: -15.6014, lng: -56.0979, ts: 1_000_000 };
    // Jitter < 25m -> 0
    expect(computeSpeedKmh(base, { lat: -15.60145, lng: -56.0979, ts: 1_015_000 })).toBe(0);
    // Intervalo curto (<5s) -> null
    expect(computeSpeedKmh(base, { lat: -15.595, lng: -56.0979, ts: 1_003_000 })).toBeNull();
    // Intervalo longo (>180s) -> null
    expect(computeSpeedKmh(base, { lat: -15.595, lng: -56.0979, ts: 1_200_000 })).toBeNull();
    // Salto irreal (>160 km/h) -> null
    expect(computeSpeedKmh(base, { lat: -15.5, lng: -56.0979, ts: 1_010_000 })).toBeNull();
    // Velocidade realista (~30 km/h em 30 s ≈ 250 m)
    const speed = computeSpeedKmh(base, { lat: -15.59915, lng: -56.0979, ts: 1_030_000 });
    expect(speed).not.toBeNull();
    expect(speed!).toBeGreaterThanOrEqual(25);
    expect(speed!).toBeLessThanOrEqual(35);
  });

  it("parseOverpassBusStops extrai paradas válidas", () => {
    const sample = {
      elements: [
        {
          type: "node",
          id: 1692052786,
          lat: -15.60666,
          lon: -56.09869,
          tags: { highway: "bus_stop", name: "Prainha", shelter: "yes", bench: "yes" },
        },
        {
          type: "node",
          id: 1746211740,
          lat: -15.59629,
          lon: -56.09291,
          tags: { highway: "bus_stop" },
        },
        { type: "way", id: 999 },
      ],
    };
    const stops = parseOverpassBusStops(sample);
    expect(stops).toHaveLength(2);
    expect(stops[0]).toEqual({
      id: "1692052786",
      lat: -15.60666,
      lng: -56.09869,
      name: "Prainha",
      shelter: true,
      bench: true,
    });
    expect(stops[1].name).toBeNull();
    expect(stops[1].shelter).toBe(false);
  });
});
