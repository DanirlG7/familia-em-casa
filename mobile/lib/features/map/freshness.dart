enum Freshness { recente, atrasada, antiga }

/// "Há quanto tempo" em português, a partir da idade em milissegundos.
String relativo(int ageMs) {
  final s = ageMs < 0 ? 0 : ageMs ~/ 1000;
  if (s < 90) return 'agora';
  final m = s ~/ 60;
  if (m < 60) return 'há $m min';
  final h = m ~/ 60;
  if (h < 24) return 'há $h h';
  return 'há ${h ~/ 24} d';
}

Freshness nivel(int ageMs) {
  if (ageMs < 3 * 60 * 1000) return Freshness.recente;
  if (ageMs < 15 * 60 * 1000) return Freshness.atrasada;
  return Freshness.antiga;
}
