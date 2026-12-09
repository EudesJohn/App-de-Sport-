import 'package:flutter_test/flutter_test.dart';
import 'package:nutrisnap/data/local/stockage_local.dart';

void main() {
  test(
    'un compte ne peut pas lire les préférences d’un autre compte',
    () async {
      final base = StockageMemoire();
      final premier = StockageCadreUtilisateur(base, 'compte-a');
      final deuxieme = StockageCadreUtilisateur(base, 'compte-b');
      await premier.ecrire(ClesStockage.profil, '{"nom":"Awa"}');
      expect(premier.lireObjet(ClesStockage.profil)?['nom'], 'Awa');
      expect(deuxieme.lire(ClesStockage.profil), isNull);
      await deuxieme.ecrire(ClesStockage.profil, '{"nom":"Kofi"}');
      expect(premier.lireObjet(ClesStockage.profil)?['nom'], 'Awa');
      await deuxieme.supprimer(ClesStockage.profil);
      expect(premier.lireObjet(ClesStockage.profil)?['nom'], 'Awa');
    },
  );

  test(
    'les anciennes données locales restent accessibles au visiteur seulement',
    () async {
      final base = StockageMemoire({ClesStockage.repas: '[{"id":"ancien"}]'});
      final visiteur = StockageCadreUtilisateur(base, 'visiteur');
      final compte = StockageCadreUtilisateur(base, 'compte-a');
      expect(visiteur.lireListe(ClesStockage.repas), hasLength(1));
      expect(compte.lireListe(ClesStockage.repas), isEmpty);
      await visiteur.supprimer(ClesStockage.repas);
      expect(visiteur.lireListe(ClesStockage.repas), isEmpty);
    },
  );
}
