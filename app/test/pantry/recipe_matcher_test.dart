import 'package:nutrisnap/domain/models/food.dart';
import 'package:nutrisnap/domain/models/recipe.dart';
import 'package:nutrisnap/domain/pantry/meal_budget.dart';
import 'package:nutrisnap/domain/pantry/pantry_item.dart';
import 'package:nutrisnap/domain/pantry/recipe_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

Food aliment(
  String id,
  String nom,
  double kcal, {
  Map<String, double> mesures = const {},
}) => Food(
  id: id,
  name: nom,
  category: FoodCategory.platsComposes,
  kcalPer100g: kcal,
  proteinPer100g: 0,
  carbsPer100g: 0,
  fatPer100g: 0,
  measures: [
    for (final entree in mesures.entries)
      FoodMeasure(label: entree.key, grams: entree.value),
  ],
);

Recipe recette(
  String id,
  String nom,
  List<(String, double, String)> ingredients, {
  int parts = 2,
  int minutes = 30,
  String? legereDe,
}) => Recipe(
  id: id,
  name: nom,
  servings: parts,
  portionLabel: '1 part',
  cookMinutes: minutes,
  steps: const ['Étape unique'],
  ingredients: [
    for (final (foodId, quantite, mesure) in ingredients)
      RecipeIngredient(
        foodId: foodId,
        quantity: quantite,
        measureLabel: mesure,
      ),
  ],
  lightVersionOf: legereDe,
);

PantryItem vivre(String foodId, {String? nom, bool prioritaire = false}) =>
    PantryItem(
      id: 'p_$foodId',
      nom: nom ?? foodId,
      foodId: foodId,
      prioritaire: prioritaire,
    );

void main() {
  final foods = {
    for (final food in [
      aliment('riz_blanc_cru', 'Riz blanc cru', 360, mesures: {'bol': 200}),
      aliment('tomate', 'Tomate', 18, mesures: {'morceau': 60}),
      aliment('oignon', 'Oignon', 40, mesures: {'morceau': 60}),
      aliment(
        'huile_arachide',
        "Huile d'arachide",
        900,
        mesures: {'cuillere_soupe': 13},
      ),
      aliment('sel', 'Sel', 0, mesures: {'cuillere_cafe': 3}),
      aliment(
        'pate_arachide',
        "Pâte d'arachide",
        588,
        mesures: {'cuillere_soupe': 16},
      ),
      aliment(
        'arachide_grillee',
        'Arachides grillées',
        580,
        mesures: {'cuillere_soupe': 15},
      ),
      aliment('poisson_fume', 'Poisson fumé', 300, mesures: {'morceau': 50}),
    ])
      food.id: food,
  };

  RecipeMatcher matcher({Set<String> baseIndisponibles = const {}}) =>
      RecipeMatcher(foodsById: foods, baseIndisponibles: baseIndisponibles);

  // Riz sauce tomate : 3 ingrédients principaux + huile et sel (base).
  final rizSauce = recette('riz_sauce', 'Riz sauce tomate', [
    ('riz_blanc_cru', 1, 'bol'),
    ('tomate', 2, 'morceau'),
    ('oignon', 1, 'morceau'),
    ('huile_arachide', 2, 'cuillere_soupe'),
    ('sel', 1, 'cuillere_cafe'),
  ]);

  group('correspondance garde-manger / recette', () {
    test('réalisable quand tous les ingrédients principaux sont là', () {
      final resultat = matcher().evaluer(rizSauce, [
        vivre('riz_blanc_cru'),
        vivre('tomate'),
        vivre('oignon'),
      ]);

      expect(resultat.status, MatchStatus.realisable);
      expect(resultat.score, 100);
      expect(resultat.manquants, isEmpty);
      expect(resultat.aTout, isTrue);
      expect(resultat.ingredientsPrincipaux, 3);
    });

    test('les aliments de base ne sont jamais signalés manquants', () {
      final resultat = matcher().evaluer(rizSauce, [
        vivre('riz_blanc_cru'),
        vivre('tomate'),
        vivre('oignon'),
      ]);

      final huile = resultat.checks.firstWhere(
        (c) => c.ingredient.foodId == 'huile_arachide',
      );
      expect(huile.estDeBase, isTrue);
      expect(huile.disponible, isTrue);
      expect(resultat.nomsManquants, isEmpty);
    });

    test(
      'un aliment de base déclaré absent redevient un ingrédient manquant',
      () {
        final resultat = matcher(baseIndisponibles: {'huile_arachide'}).evaluer(
          rizSauce,
          [vivre('riz_blanc_cru'), vivre('tomate'), vivre('oignon')],
        );

        expect(resultat.nomsManquants, contains("Huile d'arachide"));
        expect(resultat.status, MatchStatus.presque);
      },
    );

    test('deux manquants : presque réalisable ; trois : non réalisable', () {
      final deux = matcher().evaluer(rizSauce, [vivre('riz_blanc_cru')]);
      expect(deux.status, MatchStatus.presque);
      expect(deux.manquants, hasLength(2));
      expect(deux.badgeTexte, 'Il manque 2 ingrédients');

      final trois = matcher().evaluer(rizSauce, []);
      expect(trois.status, MatchStatus.non);
      expect(trois.score, 40); // seuls l'huile et le sel sont "toujours là"
    });

    test(
      'une substitution disponible est proposée pour l\'ingrédient manquant',
      () {
        final sauce = recette('sauce_arachide', 'Sauce arachide', [
          ('pate_arachide', 4, 'cuillere_soupe'),
          ('oignon', 1, 'morceau'),
        ]);

        final resultat = matcher().evaluer(sauce, [
          vivre('arachide_grillee'),
          vivre('oignon'),
        ]);

        final manquant = resultat.manquants.single;
        expect(manquant.ingredient.foodId, 'pate_arachide');
        expect(manquant.viaSubstitution, isTrue);
        expect(
          manquant.substituts.map((f) => f.id),
          contains('arachide_grillee'),
        );
        expect(
          resultat.substitutionsPossibles,
          contains("Pâte d'arachide → Arachides grillées"),
        );
        // L'ingrédient d'origine manque toujours : la recette est "presque".
        expect(resultat.status, MatchStatus.presque);
      },
    );

    test('un nom saisi librement est rapproché du catalogue', () {
      final resultat = matcher().evaluer(rizSauce, [
        const PantryItem(id: 'libre', nom: 'Riz blanc cru'),
        const PantryItem(id: 'libre2', nom: 'tomates'),
        const PantryItem(id: 'libre3', nom: 'oignon'),
      ]);

      // « tomates » au pluriel n'est pas identique à « Tomate » : normal, la
      // recherche floue du catalogue s'en charge en amont.
      expect(resultat.nomsManquants, contains('Tomate'));
      expect(resultat.manquants, hasLength(1));
    });
  });

  group('classement', () {
    final rapide = recette('riz_tomate', 'Riz tomate', [
      ('riz_blanc_cru', 1, 'bol'),
      ('tomate', 2, 'morceau'),
    ]);
    final complete = recette('riz_oignon', 'Riz oignon', [
      ('riz_blanc_cru', 1, 'bol'),
      ('oignon', 1, 'morceau'),
    ]);
    final impossible = recette('poisson_riz', 'Poisson riz', [
      ('poisson_fume', 2, 'morceau'),
      ('tomate', 1, 'morceau'),
      ('pate_arachide', 1, 'cuillere_soupe'),
    ]);

    test('réalisables d\'abord, puis presque, puis le reste', () {
      final classes = matcher().classer(
        [impossible, rapide, complete],
        [vivre('riz_blanc_cru'), vivre('oignon')],
      );

      expect(classes.first.recipe.id, 'riz_oignon');
      expect(classes.first.status, MatchStatus.realisable);
      expect(classes[1].status, MatchStatus.presque);
      expect(classes.last.recipe.id, 'poisson_riz');
      expect(classes.last.status, MatchStatus.non);
    });

    test(
      'à statut égal, la recette qui utilise un vivre prioritaire passe devant',
      () {
        final classes = matcher().classer(
          [rapide, complete],
          [
            vivre('riz_blanc_cru'),
            vivre('tomate'),
            vivre('oignon', prioritaire: true),
          ],
        );

        expect(classes.first.recipe.id, 'riz_oignon');
        expect(classes.first.utilisePrioritaire, isTrue);
      },
    );

    test('un vivre qui périme bientôt est traité comme prioritaire', () {
      final demain = DateTime.now().add(const Duration(days: 1));
      final classes = matcher().classer(
        [rapide, complete],
        [
          vivre('riz_blanc_cru'),
          vivre('tomate'),
          PantryItem(
            id: 'p_oignon',
            nom: 'Oignon',
            foodId: 'oignon',
            peremptionLe: demain,
          ),
        ],
      );

      expect(classes.first.recipe.id, 'riz_oignon');
    });
  });

  group('propositions et calories', () {
    test('les calories viennent du catalogue, pas de la recette', () {
      final budget = const MealBudget(
        objectifKcal: 1800,
        consommeKcal: 800,
        plancherKcal: 1200,
      );
      final suggestions = matcher().proposer(
        recipes: [rizSauce],
        gardeManger: [vivre('riz_blanc_cru'), vivre('tomate'), vivre('oignon')],
        budget: budget,
      );

      final suggestion = suggestions.single;
      // 1 bol de riz = 200 g × 360 kcal/100 g = 720
      // 2 tomates = 120 g × 18 = 21,6 ; 1 oignon = 60 g × 40 = 24
      // 2 c.s. d'huile = 26 g × 900 = 234 ; sel ≈ 0 → total 999,6 / 2 parts.
      expect(suggestion.kcalParPart, closeTo(499.8, 0.01));
      expect(suggestion.badge, 'Tu as tout');
      expect(suggestion.fit.verdict, FitVerdict.rentre);
    });

    test('changer la valeur d\'un aliment change la proposition', () {
      final budget = const MealBudget(
        objectifKcal: 1800,
        consommeKcal: 600,
        plancherKcal: 1200,
      );
      final foodsChers = Map<String, Food>.from(foods)
        ..['riz_blanc_cru'] = aliment(
          'riz_blanc_cru',
          'Riz blanc cru',
          720,
          mesures: {'bol': 200},
        );

      final suggestions = RecipeMatcher(foodsById: foodsChers).proposer(
        recipes: [rizSauce],
        gardeManger: [vivre('riz_blanc_cru'), vivre('tomate'), vivre('oignon')],
        budget: budget,
      );

      // Riz doublé (1 440) + 21,6 + 24 + 234 → 1 719,6 / 2 parts.
      expect(suggestions.single.kcalParPart, closeTo(859.8, 0.01));
    });

    test(
      'la version allégée est rattachée quand le plat dépasse le budget',
      () {
        final budget = const MealBudget(
          objectifKcal: 2000,
          consommeKcal: 1400,
          plancherKcal: 1200,
        );
        final legere = recette('riz_sauce_legere', 'Riz sauce tomate allégée', [
          ('riz_blanc_cru', 0.5, 'bol'),
          ('tomate', 4, 'morceau'),
          ('oignon', 1, 'morceau'),
        ], legereDe: 'riz_sauce');

        final suggestions = matcher().proposer(
          recipes: [rizSauce, legere],
          gardeManger: [
            vivre('riz_blanc_cru'),
            vivre('tomate'),
            vivre('oignon'),
          ],
          budget: budget,
        );

        final riche = suggestions.firstWhere((s) => s.recipe.id == 'riz_sauce');
        expect(riche.aUneVersionLegere, isTrue);
        expect(riche.recetteLegere?.id, 'riz_sauce_legere');
        expect(riche.kcalVersionLegere, isNotNull);
        expect(riche.economieKcal, greaterThan(0));
      },
    );

    test('les recettes non réalisables peuvent être masquées', () {
      final budget = const MealBudget(
        objectifKcal: 1800,
        consommeKcal: 600,
        plancherKcal: 1200,
      );
      final suggestions = matcher().proposer(
        recipes: [rizSauce],
        gardeManger: [],
        budget: budget,
        inclureNonRealisables: false,
      );

      expect(suggestions, isEmpty);
    });

    test(
      'le classement place la proposition qui rentre avant celle qui déborde',
      () {
        final budget = const MealBudget(
          objectifKcal: 1800,
          consommeKcal: 1600,
          plancherKcal: 1200,
        );
        final legere = recette('plat_leger', 'Plat léger', [
          ('tomate', 2, 'morceau'),
        ]);

        final suggestions = matcher().proposer(
          recipes: [rizSauce, legere],
          gardeManger: [
            vivre('riz_blanc_cru'),
            vivre('tomate'),
            vivre('oignon'),
          ],
          budget: budget,
        );

        expect(suggestions.first.recipe.id, 'plat_leger');
        expect(suggestions.first.fit.rentreDansLeBudget, isTrue);
      },
    );
  });

  group('empreinte du garde-manger (cache local)', () {
    test('indépendante de l\'ordre de saisie', () {
      final a = [
        const PantryItem(
          id: '1',
          nom: 'Riz',
          foodId: 'riz_blanc_cru',
          quantite: 2,
          unite: 'bol',
        ),
        const PantryItem(id: '2', nom: 'Tomate', foodId: 'tomate'),
      ];
      final b = [a[1], a[0]];
      expect(empreinteGardeManger(a), empreinteGardeManger(b));
    });

    test('change quand un vivre est ajouté ou marqué prioritaire', () {
      final base = [
        const PantryItem(id: '1', nom: 'Riz', foodId: 'riz_blanc_cru'),
      ];
      final avecTomate = [
        ...base,
        const PantryItem(id: '2', nom: 'Tomate', foodId: 'tomate'),
      ];
      final prioritaire = [
        const PantryItem(
          id: '1',
          nom: 'Riz',
          foodId: 'riz_blanc_cru',
          prioritaire: true,
        ),
      ];

      expect(
        empreinteGardeManger(base),
        isNot(empreinteGardeManger(avecTomate)),
      );
      expect(
        empreinteGardeManger(base),
        isNot(empreinteGardeManger(prioritaire)),
      );
    });
  });
}
