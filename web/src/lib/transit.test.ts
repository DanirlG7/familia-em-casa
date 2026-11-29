import { describe, expect, it } from "vitest";
import {
  computeSpeedKmh,
  coordCacheKey,
  decodePolyline,
  formatMinutesToHHMM,
  formatNominatimAddress,
  formatTomTomAddress,
  haversineMeters,
  parseBusNetwork,
  parseLiveBuses,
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

  it("parseLiveBuses extrai e ordena ônibus válidos do Ponto.OS", () => {
    const sample = {
      data: [
        {
          id: "1170_2104",
          prefixoVeiculo: "2104",
          placaVeiculo: "RRW8C96",
          gps: { latitude: -15.61415, longitude: -56.10919 },
          velocidadeAtual: 25.4,
          orientacaoInt: 212,
          dataTransmissao: "2026-11-29T20:42:33.000Z",
          nomeEmpresa: "RÁPIDO CUIABÁ",
          pontoMaisProximo: "FEIRA DO PORTO II",
          sinotico: {
            idLinha: "lin319",
            numeroLinha: "319",
            nomeLinha: "TRES BARRAS / PORTO",
            idTrajeto: "traj319",
            nomeTrajeto: "Altos da Gloria",
            sentidoTrajeto: "ida",
            percentTrajeto: 97,
            partidaProgramada: "15:50",
            previsaoChegada: "00:03:02",
          },
        },
        {
          id: "1170_1121",
          prefixoVeiculo: "1121",
          gps: { coordinates: [-56.0339, -15.5746] },
          velocidadeAtual: 4,
          sinotico: { idLinha: "lin308", numeroLinha: "308", nomeLinha: "TERM. CPA 3" },
        },
        { id: "broken", gps: {} },
      ],
    };
    const buses = parseLiveBuses(sample);
    expect(buses).toHaveLength(2);
    expect(buses[0].numeroLinha).toBe("308");
    expect(buses[0].lat).toBeCloseTo(-15.5746, 4);
    expect(buses[1].numeroLinha).toBe("319");
    expect(buses[1].speedKmh).toBe(25);
    expect(buses[1].pontoMaisProximo).toBe("FEIRA DO PORTO II");
  });

  it("decodePolyline decodifica polyline Google padrão 1e-5", () => {
    const pts = decodePolyline("_p~iF~ps|U_ulLnnqC_mqNvxq`@");
    expect(pts).toHaveLength(3);
    expect(pts[0][0]).toBeCloseTo(38.5, 4);
    expect(pts[0][1]).toBeCloseTo(-120.2, 4);
    expect(pts[2][0]).toBeCloseTo(43.252, 4);
    expect(pts[2][1]).toBeCloseTo(-126.453, 4);
    expect(decodePolyline("")).toEqual([]);
  });

  it("formatMinutesToHHMM formata minutos e virada de meia-noite", () => {
    expect(formatMinutesToHHMM(290)).toBe("04:50");
    expect(formatMinutesToHHMM(1450)).toBe("00:10");
    expect(formatMinutesToHHMM(NaN)).toBe("--:--");
  });

  it("parseBusNetwork mapeia lines, stops e trajetos de rede.json", () => {
    const raw = {
      v: 1,
      lines: [["lin308", "308", "TERM. CPA 3 / RIBEIRÃO DO LIPA"]],
      stops: [
        ["s1", "TERMINAL CPA 3", -15.55, -56.04, "Av. Cpa"],
        ["s2", "ANTARCTICA", -15.58, -56.11, "Av. Antartica"],
      ],
      trajetos: [
        {
          id: "traj1",
          l: 0,
          s: "ida",
          headsign: "Term CPA 3",
          ag: "VPAR",
          km: 21.9,
          min: 77,
          p: [0, 1, 999],
          poly: "_p~iF~ps|U_ulLnnqC",
          h: { u: [300, 360], s: [330], d: [400] },
        },
      ],
    };
    const net = parseBusNetwork(raw);
    expect(net).not.toBeNull();
    expect(net!.lines[0].numero).toBe("308");
    expect(net!.stops).toHaveLength(2);
    expect(net!.trajetos[0].idLinha).toBe("lin308");
    expect(net!.trajetos[0].stopIndices).toEqual([0, 1]);
    expect(net!.trajetos[0].horarios.u).toEqual([300, 360]);
  });
});
