/// Objectif d'hydratation quotidien (F5.5).
///
/// Repère simple et non culpabilisant : 30 ml par kilo de poids corporel,
/// arrondi en verres de 250 ml, borné pour rester réaliste.
library;

class HydrationPlan {
  const HydrationPlan._();

  /// Contenance d'un verre de référence.
  static const int verreMl = 250;

  /// Verres d'eau conseillés pour un poids donné (6 à 12 verres).
  static int verresParJour(double poidsKg) {
    if (poidsKg <= 0) return 8;
    final verres = ((poidsKg * 30) / verreMl).round();
    return verres < 6 ? 6 : (verres > 12 ? 12 : verres);
  }

  static double litres(int verres) => verres * verreMl / 1000;

  static String litresText(int verres) =>
      '${litres(verres).toStringAsFixed(1).replaceAll('.', ',')} L';

  /// Message affiché sur le tableau de bord selon l'avancement.
  static String message({required int bus, required int objectif}) {
    if (objectif <= 0) return '';
    if (bus >= objectif) {
      return 'Objectif d\'eau atteint. Continue à boire dès que tu as soif.';
    }
    final reste = objectif - bus;
    return reste == 1
        ? 'Encore 1 verre pour atteindre ton objectif du jour.'
        : 'Encore $reste verres pour atteindre ton objectif du jour.';
  }
}
