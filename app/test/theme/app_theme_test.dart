import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/presentation/theme/app_theme.dart';

void main() {
  test('le thème reprend le vert, le blanc et les accents du logo', () {
    final theme = AppTheme.clair();
    final scheme = theme.colorScheme;

    expect(scheme.primary, CouleursNutriSnap.vertLogo);
    expect(scheme.onPrimary, Colors.white);
    expect(scheme.secondary, CouleursNutriSnap.vertSombre);
    expect(scheme.tertiary, CouleursNutriSnap.orangeSombre);
    expect(theme.scaffoldBackgroundColor, CouleursNutriSnap.fond);
    expect(theme.cardTheme.color, Colors.white);
    expect(
      theme.filledButtonTheme.style?.backgroundColor?.resolve({}),
      CouleursNutriSnap.vertLogo,
    );
  });

  test('les couleurs de texte et de bouton respectent le contraste AA', () {
    expect(
      _contraste(CouleursNutriSnap.vertLogo, Colors.white),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contraste(CouleursNutriSnap.orangeSombre, Colors.white),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contraste(CouleursNutriSnap.texte, CouleursNutriSnap.fond),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contraste(CouleursNutriSnap.texteSecondaire, CouleursNutriSnap.fond),
      greaterThanOrEqualTo(4.5),
    );
  });
}

double _contraste(Color premier, Color second) {
  double luminance(Color couleur) {
    double canal(int composant) {
      final valeur = composant / 255;
      final composante = valeur <= 0.04045
          ? valeur / 12.92
          : math.pow((valeur + 0.055) / 1.055, 2.4).toDouble();
      return composante;
    }

    return 0.2126 * canal((couleur.r * 255).round()) +
        0.7152 * canal((couleur.g * 255).round()) +
        0.0722 * canal((couleur.b * 255).round());
  }

  final l1 = luminance(premier);
  final l2 = luminance(second);
  final plusClair = l1 > l2 ? l1 : l2;
  final plusSombre = l1 > l2 ? l2 : l1;
  return (plusClair + 0.05) / (plusSombre + 0.05);
}
