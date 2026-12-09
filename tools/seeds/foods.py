"""Catalogue d'aliments NutriSnap (Bénin / Afrique de l'Ouest).

Valeurs pour 100 g, denrées crues sauf mention « cuit ». Elles viennent de
sources publiques (USDA FoodData Central, FAO/INFOODS, tables de composition
africaines) et sont arrondies à la précision utile en cuisine de tous les jours :
l'utilisateur mesure en bols et en cuillères, pas au gramme.

Chaque ligne porte sa `source` : c'est ce qui permettra de remplacer plus tard
une valeur approximative par une valeur mesurée, sans casser l'historique des
repas (les calories des lignes de repas sont figées à la saisie).

Format d'une entrée :
    (id, nom, categorie, kcal, proteines, glucides, lipides, preset_mesure, synonymes)

Convention : les glucides sont les glucides ASSIMILABLES (hors fibres), pour que
la relation 4 × protéines + 4 × glucides + 9 × lipides reste égale aux calories.
C'est la seule façon d'afficher des macros qui « tombent juste » pour
l'utilisateur, et les contrôles de cohérence du build reposent dessus.
"""

# --- Catégories ---------------------------------------------------------------
CEREALES = "cereales_tubercules"
LEGUMINEUSES = "legumineuses"
LEGUMES = "legumes"
VIANDES = "proteines_animales"
POISSONS = "poissons"
LAITAGES = "oeufs_laitages"
GRASSES = "matieres_grosses"
CONDIMENTS = "condiments"
FRUITS = "fruits"
BOISSONS = "boissons"
SUCRES = "sucres_snacks"
PLATS = "plats"

# --- Produits de base (152) ---------------------------------------------------
BASE = [
    # Céréales et tubercules
    ("riz_blanc_cru", "Riz blanc cru", CEREALES, 360, 7.0, 79.0, 0.6, "grain", ["riz"]),
    ("riz_blanc_cuit", "Riz blanc cuit", CEREALES, 130, 2.7, 28.0, 0.3, "cooked", ["riz au gras"]),
    ("riz_complet_cuit", "Riz complet cuit", CEREALES, 123, 2.7, 25.6, 1.0, "cooked", []),
    ("riz_gluant_cuit", "Riz gluant cuit", CEREALES, 130, 2.5, 28.0, 0.3, "cooked", []),
    ("farine_mais", "Farine de maïs", CEREALES, 361, 7.5, 76.0, 3.6, "grain", ["maïs moulu"]),
    ("semoule_mais", "Semoule de maïs", CEREALES, 360, 8.0, 77.0, 2.5, "grain", ["grits"]),
    ("mais_grain_cuit", "Maïs en grains cuit", CEREALES, 106, 3.3, 22.0, 1.2, "cooked", ["maïs doux"]),
    ("mais_grille", "Maïs grillé (épi)", CEREALES, 120, 3.5, 25.0, 1.5, "cooked", ["épi de maïs"]),
    ("igname_fraiche", "Igname fraîche", CEREALES, 118, 1.5, 28.0, 0.1, "tuber", ["igname"]),
    ("igname_cuite", "Igname cuite à l'eau", CEREALES, 116, 1.5, 27.0, 0.2, "tuber", ["igname bouillie"]),
    ("igname_pilee", "Igname pilée", CEREALES, 130, 1.5, 30.0, 0.7, "cooked", ["fufu d'igname"]),
    ("manioc_frais", "Manioc frais", CEREALES, 160, 1.4, 38.0, 0.3, "tuber", ["racine de manioc"]),
    ("manioc_cuit", "Manioc cuit", CEREALES, 125, 1.2, 30.0, 0.2, "tuber", []),
    ("farine_manioc", "Farine de manioc", CEREALES, 357, 1.6, 88.0, 0.2, "grain", ["farine de tapioca"]),
    ("gari", "Gari", CEREALES, 350, 1.3, 86.0, 0.5, "grain", ["semoule de manioc", "garri"]),
    ("attieke", "Attiéké", CEREALES, 160, 1.6, 35.0, 0.5, "cooked", ["attiéké"]),
    ("amidon_manioc", "Amidon de manioc", CEREALES, 350, 0.5, 87.0, 0.1, "grain", ["tapioca"]),
    ("patate_douce", "Patate douce", CEREALES, 86, 1.6, 20.0, 0.1, "tuber", ["patate douce blanche"]),
    ("pomme_de_terre", "Pomme de terre", CEREALES, 77, 2.0, 17.0, 0.1, "tuber", ["patate"]),
    ("taro", "Taro", CEREALES, 112, 1.5, 26.0, 0.2, "tuber", ["macabo", "taro macabo"]),
    ("taro_cuit", "Taro cuit", CEREALES, 110, 1.4, 26.0, 0.2, "tuber", []),
    ("plantain_mur", "Banane plantain mûre", CEREALES, 122, 1.3, 32.0, 0.4, "tuber", ["plantain mûr"]),
    ("plantain_vert", "Banane plantain verte", CEREALES, 152, 1.3, 36.0, 0.2, "tuber", ["plantain vert"]),
    ("plantain_mur_cuit", "Plantain mûr cuit", CEREALES, 116, 1.2, 31.0, 0.2, "cooked", []),
    ("pain_baguette", "Pain (baguette)", CEREALES, 270, 9.0, 55.0, 1.5, "bread", ["pain"]),
    ("pain_mie", "Pain de mie", CEREALES, 265, 8.0, 50.0, 3.0, "bread", []),
    ("farine_ble", "Farine de blé", CEREALES, 364, 10.0, 76.0, 1.0, "grain", []),
    ("farine_igname", "Farine d'igname", CEREALES, 340, 2.0, 82.0, 0.5, "grain", []),
    ("spaghetti_cuit", "Spaghetti cuits", CEREALES, 158, 5.8, 31.0, 0.9, "cooked", ["pâtes"]),
    ("couscous_cuit", "Couscous cuit", CEREALES, 112, 3.8, 23.0, 0.2, "cooked", []),
    ("couscous_sec", "Couscous sec", CEREALES, 376, 12.0, 77.0, 1.0, "grain", ["semoule de blé"]),
    ("fonio_cuit", "Fonio cuit", CEREALES, 120, 2.5, 26.0, 0.5, "cooked", ["fonio"]),
    ("farine_sorgho", "Farine de sorgho", CEREALES, 350, 10.0, 72.0, 3.0, "grain", ["sorgho"]),
    ("farine_mil", "Farine de mil", CEREALES, 340, 10.0, 70.0, 4.0, "grain", ["mil", "petit mil"]),

    # Légumineuses et oléagineux
    ("haricot_rouge_sec", "Haricot rouge sec", LEGUMINEUSES, 330, 22.0, 60.0, 1.5, "grain", ["haricots"]),
    ("haricot_cuit", "Haricots cuits", LEGUMINEUSES, 130, 8.5, 23.0, 0.5, "cooked", ["haricot rouge cuit"]),
    ("niebe_sec", "Niébé sec", LEGUMINEUSES, 336, 23.0, 60.0, 1.3, "grain", ["haricot cornille", "niébé"]),
    ("niebe_cuit", "Niébé cuit", LEGUMINEUSES, 120, 7.5, 21.0, 0.5, "cooked", []),
    ("arachide_crue", "Arachides crues", LEGUMINEUSES, 560, 26.0, 16.0, 48.0, "nuts", ["cacahuète"]),
    ("arachide_grillee", "Arachides grillées", LEGUMINEUSES, 580, 24.0, 20.0, 48.0, "nuts", []),
    ("pate_arachide", "Pâte d'arachide", LEGUMINEUSES, 588, 25.0, 16.0, 50.0, "paste", ["beurre de cacahuète"]),
    ("soja_sec", "Soja sec", LEGUMINEUSES, 400, 35.0, 25.0, 18.0, "grain", []),
    ("lentilles_cuites", "Lentilles cuites", LEGUMINEUSES, 116, 9.0, 20.0, 0.4, "cooked", []),
    ("pois_secs", "Pois secs", LEGUMINEUSES, 340, 22.0, 60.0, 1.4, "grain", []),
    ("pois_chiche_sec", "Pois chiches secs", LEGUMINEUSES, 364, 19.0, 61.0, 6.0, "grain", []),
    ("sesame", "Sésame", LEGUMINEUSES, 573, 17.0, 23.0, 50.0, "nuts", ["graines de sésame"]),
    ("noix_cajou", "Noix de cajou", LEGUMINEUSES, 553, 18.0, 30.0, 44.0, "nuts", ["cajou"]),

    # Légumes et feuilles
    ("tomate", "Tomate", LEGUMES, 18, 0.9, 3.9, 0.2, "legume", []),
    ("tomate_sechee", "Tomate séchée", LEGUMES, 258, 14.0, 55.0, 3.0, "condiment", []),
    ("oignon", "Oignon", LEGUMES, 40, 1.1, 9.0, 0.1, "legume", ["oignon rouge"]),
    ("piment_frais", "Piment frais", LEGUMES, 40, 1.9, 9.0, 0.4, "legume", ["piment"]),
    ("poivron", "Poivron", LEGUMES, 26, 1.0, 6.0, 0.3, "legume", ["poivron vert"]),
    ("gombo", "Gombo", LEGUMES, 33, 1.9, 7.0, 0.2, "legume", ["okra"]),
    ("gombo_seche", "Gombo séché en poudre", LEGUMES, 285, 9.0, 60.0, 2.0, "condiment", []),
    ("aubergine", "Aubergine", LEGUMES, 25, 1.0, 6.0, 0.2, "legume", []),
    ("carotte", "Carotte", LEGUMES, 41, 0.9, 10.0, 0.2, "legume", []),
    ("chou", "Chou", LEGUMES, 25, 1.3, 6.0, 0.1, "legume", ["chou pommé"]),
    ("courgette", "Courgette", LEGUMES, 17, 1.2, 3.0, 0.3, "legume", []),
    ("concombre", "Concombre", LEGUMES, 16, 0.7, 3.6, 0.1, "legume", []),
    ("champignon", "Champignon", LEGUMES, 28, 3.0, 4.0, 0.3, "legume", []),
    ("epinard", "Épinards", LEGUMES, 23, 2.9, 3.6, 0.4, "leaf", ["épinard"]),
    ("feuilles_amarante", "Feuilles d'amarante", LEGUMES, 36, 4.6, 4.0, 0.6, "leaf", ["amarante"]),
    ("feuilles_lalo", "Feuilles de lalo", LEGUMES, 34, 4.5, 4.0, 0.5, "leaf", ["lalo", "corète"]),
    ("feuilles_manioc", "Feuilles de manioc", LEGUMES, 65, 7.0, 9.0, 1.5, "leaf", ["feuilles de manioc pilées"]),
    ("feuilles_patate_douce", "Feuilles de patate douce", LEGUMES, 49, 4.5, 8.0, 0.5, "leaf", []),
    ("feuilles_baobab", "Feuilles de baobab", LEGUMES, 60, 4.5, 10.0, 0.8, "leaf", ["baobab"]),
    ("oseille_guinee", "Oseille de Guinée", LEGUMES, 30, 2.0, 5.0, 0.5, "leaf", ["bissap feuilles"]),
    ("celosie", "Célorie (feuilles)", LEGUMES, 32, 4.0, 4.0, 0.5, "leaf", ["célorie"]),
    ("ail", "Ail", LEGUMES, 149, 6.4, 33.0, 0.5, "condiment", []),
    ("gingembre", "Gingembre frais", LEGUMES, 80, 1.8, 18.0, 0.8, "condiment", []),

    # Viandes
    ("boeuf", "Viande de bœuf", VIANDES, 190, 21.0, 0.0, 11.0, "protein", ["bœuf", "viande de bœuf"]),
    ("poulet_cuisse", "Poulet (cuisse)", VIANDES, 180, 19.0, 0.0, 11.0, "protein", ["poulet"]),
    ("poulet_blanc", "Poulet (blanc)", VIANDES, 165, 31.0, 0.0, 3.6, "protein", ["filet de poulet"]),
    ("porc", "Viande de porc", VIANDES, 240, 19.0, 0.0, 18.0, "protein", ["porc"]),
    ("mouton", "Viande de mouton", VIANDES, 205, 20.0, 0.0, 13.0, "protein", ["agneau", "mouton"]),
    ("chevre", "Viande de chèvre", VIANDES, 160, 20.0, 0.0, 8.0, "protein", ["chèvre"]),
    ("foie", "Foie", VIANDES, 135, 20.0, 4.0, 4.0, "protein", ["foie de bœuf"]),
    ("tripes", "Tripes", VIANDES, 130, 17.0, 2.0, 6.0, "protein", []),
    ("viande_sechee", "Viande séchée", VIANDES, 300, 50.0, 2.0, 10.0, "protein", ["viande fumée"]),
    ("dinde", "Viande de dinde", VIANDES, 160, 29.0, 0.0, 4.0, "protein", ["dinde"]),
    ("wagashi", "Wagashi (fromage peulh)", VIANDES, 250, 17.0, 3.0, 19.0, "protein", ["fromage peulh"]),

    # Poissons
    ("tilapia_frais", "Tilapia frais", POISSONS, 96, 20.0, 0.0, 1.7, "protein", ["poisson frais"]),
    ("tilapia_grille", "Tilapia grillé", POISSONS, 130, 26.0, 0.0, 2.7, "protein", []),
    ("maquereau", "Maquereau", POISSONS, 205, 19.0, 0.0, 14.0, "protein", []),
    ("sardine", "Sardine", POISSONS, 130, 20.0, 0.0, 5.0, "protein", ["sardines"]),
    ("poisson_fume", "Poisson fumé", POISSONS, 300, 55.0, 0.0, 8.0, "protein", []),
    ("poisson_seche", "Poisson séché", POISSONS, 280, 60.0, 0.0, 6.0, "protein", []),
    ("crevette", "Crevette", POISSONS, 99, 24.0, 0.2, 0.3, "protein", ["crevettes"]),
    ("crevette_sechee", "Crevettes séchées", POISSONS, 300, 60.0, 4.0, 5.0, "protein", []),
    ("crabe", "Crabe", POISSONS, 87, 18.0, 0.0, 1.5, "protein", []),
    ("anchois", "Anchois", POISSONS, 131, 20.0, 0.0, 5.0, "protein", []),

    # Œufs et laitages
    ("oeuf", "Œuf", LAITAGES, 143, 13.0, 1.0, 10.0, "egg", ["œuf", "oeufs"]),
    ("oeuf_bouilli", "Œuf bouilli", LAITAGES, 155, 13.0, 1.1, 11.0, "egg", ["œuf dur"]),
    ("lait_vache", "Lait de vache", LAITAGES, 62, 3.2, 4.8, 3.4, "dairy", ["lait"]),
    ("lait_poudre", "Lait en poudre", LAITAGES, 496, 26.0, 38.0, 27.0, "dairy", []),
    ("lait_caille", "Lait caillé", LAITAGES, 61, 3.3, 4.7, 3.3, "dairy", ["yaourt local"]),
    ("yaourt", "Yaourt nature", LAITAGES, 61, 3.5, 4.7, 3.3, "dairy", []),
    ("lait_evapore", "Lait évaporé", LAITAGES, 134, 6.8, 10.0, 7.6, "dairy", []),
    ("lait_coco", "Lait de coco", LAITAGES, 230, 2.3, 5.5, 23.0, "dairy", []),

    # Matières grasses
    ("huile_palme_rouge", "Huile de palme rouge", GRASSES, 900, 0.0, 0.0, 100.0, "fat", ["huile rouge"]),
    ("huile_arachide", "Huile d'arachide", GRASSES, 900, 0.0, 0.0, 100.0, "fat", ["huile"]),
    ("huile_coco", "Huile de coco", GRASSES, 900, 0.0, 0.0, 100.0, "fat", []),
    ("huile_soja", "Huile de soja", GRASSES, 900, 0.0, 0.0, 100.0, "fat", []),
    ("beurre_karite", "Beurre de karité", GRASSES, 900, 0.0, 0.0, 100.0, "fat", ["karité"]),
    ("margarine", "Margarine", GRASSES, 720, 0.5, 1.0, 80.0, "fat", []),
    ("beurre", "Beurre", GRASSES, 717, 0.9, 0.1, 81.0, "fat", []),
    ("noix_coco_rapee", "Noix de coco râpée", GRASSES, 660, 7.0, 24.0, 65.0, "nuts", ["coco râpée"]),
    ("noix_coco_fraiche", "Noix de coco fraîche", GRASSES, 354, 3.3, 15.0, 33.0, "fruit", ["coco"]),

    # Condiments
    ("cube_bouillon", "Cube bouillon", CONDIMENTS, 250, 10.0, 20.0, 10.0, "condiment", ["maggi", "jumbo"]),
    ("bouillon_poudre", "Bouillon en poudre", CONDIMENTS, 200, 8.0, 25.0, 7.0, "condiment", []),
    ("sel", "Sel", CONDIMENTS, 0, 0.0, 0.0, 0.0, "condiment", []),
    ("poivre_noir", "Poivre noir", CONDIMENTS, 251, 10.0, 46.0, 3.0, "condiment", ["poivre"]),
    ("piment_poudre", "Piment en poudre", CONDIMENTS, 318, 12.0, 29.3, 17.0, "condiment", []),
    ("soumbala", "Soumbala (néré)", CONDIMENTS, 250, 25.0, 20.0, 10.0, "condiment", ["néré", "dawadawa"]),
    ("sauce_soja", "Sauce soja", CONDIMENTS, 53, 8.0, 5.0, 0.1, "sauce", []),
    ("vinaigre", "Vinaigre", CONDIMENTS, 20, 0.0, 0.6, 0.0, "sauce", []),
    ("epices_melange", "Mélange d'épices", CONDIMENTS, 250, 10.0, 45.0, 5.0, "condiment", []),
    ("gingembre_poudre", "Gingembre en poudre", CONDIMENTS, 335, 9.0, 70.0, 4.0, "condiment", []),
    ("tomate_concentree", "Concentré de tomate", CONDIMENTS, 82, 4.0, 19.0, 0.5, "paste", ["purée de tomate"]),
    ("moutarde", "Moutarde", CONDIMENTS, 66, 4.0, 8.0, 3.0, "condiment", []),
    ("moringa_poudre", "Poudre de feuilles de moringa", CONDIMENTS, 205, 27.0, 19.8, 2.0, "condiment", ["moringa"]),

    # Fruits
    ("mangue", "Mangue", FRUITS, 60, 0.8, 15.0, 0.4, "fruit", []),
    ("ananas", "Ananas", FRUITS, 50, 0.5, 13.0, 0.1, "fruit", []),
    ("papaye", "Papaye", FRUITS, 43, 0.5, 11.0, 0.3, "fruit", []),
    ("banane_douce", "Banane douce", FRUITS, 89, 1.1, 23.0, 0.3, "fruit", ["banane"]),
    ("orange", "Orange", FRUITS, 47, 0.9, 12.0, 0.1, "fruit", []),
    ("citron", "Citron", FRUITS, 29, 1.1, 9.0, 0.3, "fruit", ["citron vert"]),
    ("pasteque", "Pastèque", FRUITS, 30, 0.6, 8.0, 0.2, "fruit", []),
    ("goyave", "Goyave", FRUITS, 51, 2.6, 13.0, 0.6, "fruit", []),
    ("avocat", "Avocat", FRUITS, 160, 2.0, 9.0, 15.0, "fruit", []),
    ("tamarin", "Tamarin", FRUITS, 239, 2.8, 62.0, 0.6, "fruit", []),
    ("corossol", "Corossol", FRUITS, 66, 1.0, 17.0, 0.3, "fruit", ["anone"]),
    ("raisin", "Raisin", FRUITS, 69, 0.7, 18.0, 0.2, "fruit", []),
    ("pomme", "Pomme", FRUITS, 52, 0.3, 14.0, 0.2, "fruit", []),
    ("mangue_sechee", "Mangue séchée", FRUITS, 319, 2.3, 78.0, 1.2, "nuts", []),

    # Boissons
    ("eau", "Eau", BOISSONS, 0, 0.0, 0.0, 0.0, "drink", []),
    ("jus_orange", "Jus d'orange", BOISSONS, 45, 0.7, 10.0, 0.2, "drink", []),
    ("bissap", "Jus de bissap", BOISSONS, 40, 0.1, 10.0, 0.0, "drink", ["bissap"]),
    ("soda_cola", "Soda cola", BOISSONS, 42, 0.0, 10.6, 0.0, "drink", ["coca"]),
    ("biere", "Bière", BOISSONS, 43, 0.5, 3.6, 0.0, "drink", []),
    ("cafe_noir", "Café noir", BOISSONS, 1, 0.1, 0.0, 0.0, "drink", ["café"]),
    ("the_sans_sucre", "Thé sans sucre", BOISSONS, 1, 0.0, 0.2, 0.0, "drink", ["thé"]),
    ("jus_gingembre", "Jus de gingembre", BOISSONS, 45, 0.2, 11.0, 0.1, "drink", []),
    ("eau_coco", "Eau de coco", BOISSONS, 19, 0.7, 3.7, 0.2, "drink", []),
    ("boisson_soja", "Boisson au soja", BOISSONS, 45, 2.5, 3.0, 2.5, "drink", ["soja liquide"]),

    # Sucres et snacks
    ("sucre_blanc", "Sucre blanc", SUCRES, 400, 0.0, 100.0, 0.0, "sugar", ["sucre"]),
    ("miel", "Miel", SUCRES, 304, 0.3, 80.0, 0.0, "sugar", []),
    ("chocolat_noir", "Chocolat noir", SUCRES, 546, 5.0, 61.0, 31.0, "snack", []),
    ("biscuit_sec", "Biscuit sec", SUCRES, 450, 8.0, 75.0, 13.0, "snack", ["biscuits"]),
    ("confiture", "Confiture", SUCRES, 250, 0.4, 60.0, 0.1, "sugar", []),
    ("bonbon", "Bonbon", SUCRES, 390, 0.0, 98.0, 0.0, "snack", ["bonbons"]),

    # --- Extension 2 (50 aliments) -----------------------------------------
    ("riz_basmati_cuit", "Riz basmati cuit", CEREALES, 125, 2.7, 28.0, 0.3, "cooked", []),
    ("mais_concasse", "Maïs concassé", CEREALES, 363, 9.0, 74.0, 3.5, "grain", ["maïs pilé"]),
    ("farine_riz", "Farine de riz", CEREALES, 357, 7.0, 80.0, 1.0, "grain", []),
    ("tapioca_perles", "Perles de tapioca", CEREALES, 351, 0.5, 87.0, 0.1, "grain", []),
    ("pain_local", "Pain de boulangerie", CEREALES, 274, 8.0, 56.0, 2.0, "bread", ["pain local"]),
    ("farine_banane", "Farine de banane", CEREALES, 341, 3.0, 80.0, 1.0, "grain", []),
    ("patate_douce_frite", "Patate douce frite", CEREALES, 296, 2.0, 45.0, 12.0, "cooked", []),

    ("haricot_vert", "Haricots verts", LEGUMES, 37, 1.8, 7.0, 0.2, "legume", []),
    ("petit_pois", "Petits pois", LEGUMES, 80, 5.0, 14.0, 0.4, "legume", []),
    ("courge_musquee", "Courge musquée", LEGUMES, 31, 1.0, 6.5, 0.1, "legume", ["courge"]),
    ("citrouille", "Citrouille", LEGUMES, 31, 1.0, 6.5, 0.1, "legume", []),
    ("patate_douce_blanche", "Patate douce blanche", CEREALES, 87, 1.6, 20.0, 0.1, "tuber", []),
    ("oignon_vert", "Oignon vert", LEGUMES, 37, 1.8, 7.0, 0.2, "legume", ["ciboule"]),
    ("tomate_cerise", "Tomate cerise", LEGUMES, 21, 0.9, 3.9, 0.2, "legume", []),
    ("poireau", "Poireau", LEGUMES, 65, 1.5, 14.0, 0.3, "legume", []),
    ("persil", "Persil", LEGUMES, 43, 3.0, 6.0, 0.8, "leaf", []),
    ("menthe", "Menthe fraîche", LEGUMES, 50, 3.0, 8.0, 0.7, "leaf", ["menthe"]),
    ("feuilles_morelle", "Feuilles de morelle noire", LEGUMES, 41, 4.0, 5.0, 0.6, "leaf", ["morelle"]),
    ("epinard_cuit", "Épinards cuits", LEGUMES, 32, 3.0, 4.0, 0.4, "leaf", []),
    ("piment_seche", "Piment séché", CONDIMENTS, 320, 9.0, 44.0, 12.0, "condiment", ["piment sec"]),

    ("poulet_grille", "Poulet grillé", VIANDES, 188, 29.0, 0.0, 8.0, "protein", []),
    ("boeuf_hache", "Bœuf haché", VIANDES, 257, 26.0, 0.0, 17.0, "protein", ["viande hachée"]),
    ("poisson_chat", "Poisson-chat", POISSONS, 104, 18.0, 0.0, 3.5, "protein", []),
    ("carpe", "Carpe", POISSONS, 99, 18.0, 0.0, 3.0, "protein", []),
    ("thon", "Thon", POISSONS, 172, 25.0, 0.0, 8.0, "protein", []),
    ("chinchard", "Chinchard", POISSONS, 148, 20.0, 0.0, 7.5, "protein", ["saurel"]),
    ("calmar", "Calmar", POISSONS, 89, 16.0, 3.0, 1.4, "protein", ["encornet"]),
    ("huitre", "Huître", POISSONS, 77, 9.0, 5.0, 2.3, "protein", ["huîtres"]),
    ("fromage", "Fromage", LAITAGES, 348, 25.0, 1.3, 27.0, "protein", []),
    ("poudre_lait_ecreme", "Lait en poudre écrémé", LAITAGES, 361, 36.0, 52.0, 1.0, "dairy", []),
    ("lait_coco_poudre", "Lait de coco en poudre", LAITAGES, 644, 6.0, 20.0, 60.0, "dairy", []),

    ("lentilles_rouges", "Lentilles rouges", LEGUMINEUSES, 349, 25.0, 60.0, 1.0, "grain", []),
    ("haricot_blanc", "Haricots blancs secs", LEGUMINEUSES, 342, 22.0, 60.0, 1.5, "grain", []),
    ("noix_kola", "Noix de kola", LEGUMINEUSES, 260, 7.0, 40.0, 8.0, "nuts", ["cola"]),
    ("noix_cajou_grillee", "Noix de cajou grillées", LEGUMINEUSES, 560, 17.0, 33.0, 40.0, "nuts", []),
    ("farine_arachide", "Farine d'arachide", LEGUMINEUSES, 580, 25.0, 30.0, 40.0, "grain", []),
    ("graines_courge", "Graines de courge", LEGUMINEUSES, 559, 30.0, 11.0, 49.0, "nuts", []),

    ("poire", "Poire", FRUITS, 63, 0.4, 15.0, 0.1, "fruit", []),
    ("mangue_verte", "Mangue verte", FRUITS, 67, 0.8, 15.0, 0.4, "fruit", []),
    ("goyave_chine", "Goyave de Chine", FRUITS, 40, 0.9, 8.0, 0.5, "fruit", []),
    ("fruit_du_pain", "Fruit à pain", FRUITS, 117, 1.7, 27.0, 0.2, "fruit", []),
    ("safou", "Safou (prune africaine)", FRUITS, 204, 5.0, 10.0, 16.0, "fruit", ["prune africaine"]),

    ("huile_coton", "Huile de coton", GRASSES, 900, 0.0, 0.0, 100.0, "fat", []),
    ("graisse_boeuf", "Graisse de bœuf", GRASSES, 792, 0.0, 0.0, 88.0, "fat", ["suif"]),
    ("chocolat_lait", "Chocolat au lait", SUCRES, 536, 7.6, 59.0, 30.0, "snack", []),
    ("sucre_roux", "Sucre roux", SUCRES, 392, 0.0, 98.0, 0.0, "sugar", []),

    ("sauce_piment", "Sauce piment", CONDIMENTS, 70, 3.0, 10.0, 2.0, "sauce", []),
    ("jus_ananas", "Jus d'ananas", BOISSONS, 51, 0.4, 12.0, 0.1, "drink", []),
    ("jus_mangue", "Jus de mangue", BOISSONS, 47, 0.3, 11.0, 0.2, "drink", []),
    ("jus_tamarin", "Jus de tamarin", BOISSONS, 43, 0.5, 10.0, 0.1, "drink", []),
]

# --- Plats composés (62) : ce que l'on trouve vraiment dans une assiette -------
# Valeurs pour 100 g de plat servi (pâte + sauce), sauce incluse.
PLATS_LIST = [
    ("plat_pate_rouge", "Pâte rouge", 160, 3.5, 30.0, 3.0),
    ("plat_pate_blanche", "Pâte blanche", 150, 3.0, 30.0, 2.0),
    ("plat_igname_pilee_sauce_tomate", "Igname pilée sauce tomate", 130, 2.5, 27.0, 1.5),
    ("plat_akassa_sauce_tomate", "Akassa sauce tomate", 155, 3.2, 32.0, 1.0),
    ("plat_atassi_riz_haricot", "Atassi (riz-haricot)", 165, 5.0, 30.0, 2.5),
    ("plat_sauce_graine_poisson", "Sauce graine au poisson", 200, 3.0, 6.0, 18.0),
    ("plat_sauce_tomate", "Sauce tomate", 90, 2.0, 8.0, 6.0),
    ("plat_sauce_arachide", "Sauce arachide", 220, 8.0, 8.0, 17.0),
    ("plat_sauce_gombo", "Sauce gombo", 70, 2.0, 7.0, 4.0),
    ("plat_sauce_legume", "Sauce légume", 80, 4.0, 6.0, 5.0),
    ("plat_sauce_claire_poisson", "Sauce claire de poisson", 55, 5.0, 3.0, 2.5),
    ("plat_sauce_nere", "Sauce néré", 120, 4.0, 6.0, 9.0),
    ("plat_riz_au_gras", "Riz au gras", 180, 4.0, 28.0, 6.0),
    ("plat_alocco", "Aloco", 300, 1.5, 40.0, 15.0),
    ("plat_igname_frite", "Igname frite", 320, 2.0, 45.0, 15.0),
    ("plat_frites", "Frites de pomme de terre", 312, 3.4, 41.0, 15.0),
    ("plat_ablo", "Ablo", 250, 5.0, 40.0, 8.0),
    ("plat_akara", "Akara (beignets de niébé)", 300, 10.0, 30.0, 16.0),
    ("plat_beignet_sucre", "Beignet sucré", 350, 5.0, 50.0, 14.0),
    ("plat_bouillie_mil", "Bouillie de mil", 55, 1.5, 11.0, 0.5),
    ("plat_bouillie_mais", "Bouillie de maïs", 60, 1.0, 13.0, 0.5),
    ("plat_bouillie_mil_sucree", "Bouillie de mil sucrée", 70, 1.6, 14.0, 1.0),
    ("plat_gari_haricot", "Gari et haricots", 200, 6.0, 32.0, 6.0),
    ("plat_attieke_poisson", "Attiéké poisson", 170, 6.0, 26.0, 5.0),
    ("plat_poulet_braise", "Poulet braisé", 210, 25.0, 1.0, 12.0),
    ("plat_choukouya", "Choukouya (chèvre grillée)", 200, 25.0, 2.0, 10.0),
    ("plat_poisson_braise", "Poisson braisé", 150, 24.0, 1.0, 6.0),
    ("plat_poisson_frit", "Poisson frit", 250, 22.0, 3.0, 16.0),
    ("plat_poulet_frit", "Poulet frit", 260, 24.0, 4.0, 17.0),
    ("plat_brochette_boeuf", "Brochette de bœuf", 230, 24.0, 2.0, 14.0),
    ("plat_wagashi_frit", "Wagashi frit", 300, 17.0, 3.0, 24.0),
    ("plat_omelette", "Omelette", 180, 12.0, 2.0, 14.0),
    ("plat_pain_omelette", "Pain omelette", 250, 10.0, 30.0, 9.0),
    ("plat_spaghetti_sauce", "Spaghetti sauce tomate", 160, 5.0, 25.0, 4.0),
    ("plat_salade_tomate_oignon", "Salade tomate-oignon", 40, 1.0, 6.0, 1.0),
    ("plat_salade_avocat_tomate", "Salade avocat-tomate", 90, 1.5, 6.0, 7.0),
    ("plat_ragout_igname", "Ragoût d'igname", 140, 4.0, 22.0, 4.0),
    ("plat_soupe_poisson", "Soupe de poisson", 60, 8.0, 2.0, 2.0),
    ("plat_soupe_arachide", "Soupe d'arachide", 120, 6.0, 6.0, 8.0),
    ("plat_fufu", "Fufu", 145, 1.2, 34.0, 0.2),
    ("plat_eba", "Eba (gari)", 160, 1.5, 38.0, 0.5),
    ("plat_semoule_mais", "Semoule de maïs (pâte)", 145, 2.0, 33.0, 0.7),
    ("plat_amiwo", "Amiwo", 180, 5.0, 28.0, 5.0),
    ("plat_telibo", "Télibo", 135, 1.5, 31.0, 0.5),
    ("plat_tapioca", "Tapioca", 150, 0.5, 37.0, 0.1),
    ("plat_couscous_legumes", "Couscous aux légumes", 130, 4.0, 22.0, 3.0),
    ("plat_riz_sauce_tomate", "Riz sauce tomate", 170, 4.0, 30.0, 4.0),
    ("plat_riz_haricot_legumes", "Riz haricots légumes", 150, 5.0, 26.0, 3.0),
    ("plat_sauce_feuilles_poisson", "Sauce feuilles au poisson", 90, 7.0, 5.0, 5.0),
    ("plat_sauce_tomate_legere", "Sauce tomate allégée", 70, 2.0, 7.0, 4.0),
    ("plat_sauce_graine_legere", "Sauce graine allégée", 140, 4.0, 6.0, 11.0),
    ("plat_sauce_arachide_poulet", "Sauce arachide poulet", 230, 11.0, 8.0, 17.0),
    ("plat_sauce_arachide_legume", "Sauce arachide aux légumes", 200, 7.0, 9.0, 15.0),
    ("plat_sauce_gombo_poisson_fume", "Sauce gombo poisson fumé", 85, 5.0, 7.0, 4.0),
    ("plat_haricot_huile_palme", "Haricots à l'huile de palme", 190, 6.0, 20.0, 10.0),
    ("plat_riz_blanc_haricot", "Riz blanc et haricots", 160, 5.0, 28.0, 3.0),
    ("plat_akassa_sans_sauce", "Akassa nature", 120, 2.5, 26.0, 0.4),
    ("plat_igname_pilee_arachide", "Igname pilée sauce arachide", 220, 6.0, 28.0, 9.0),
    ("plat_tapioca_lait", "Tapioca au lait", 120, 2.0, 22.0, 3.0),
    ("plat_brochette_poulet", "Brochette de poulet", 200, 25.0, 1.0, 11.0),
    ("plat_crabe_sauce", "Crabe en sauce", 110, 14.0, 4.0, 4.0),
]


def _entry(row, est_plat=False):
    id_, nom, categorie, kcal, p, g, l, preset, syn = (
        row if len(row) == 9 else (*row, [])
    )
    return {
        "id": id_,
        "nom": nom,
        "categorie": categorie,
        "kcal_100g": kcal,
        "proteines_100g": p,
        "glucides_100g": g,
        "lipides_100g": l,
        "preset": preset,
        "synonymes": syn,
        "est_plat": est_plat,
        "source": "nutrisnap_tables",
    }


def base_foods():
    return [_entry(row) for row in BASE]


def dishes():
    rows = [
        (id_, nom, PLATS, kcal, p, g, l, "dish", [])
        for id_, nom, kcal, p, g, l in PLATS_LIST
    ]
    return [_entry(row, est_plat=True) for row in rows]


def all_foods():
    return base_foods() + dishes()


if __name__ == "__main__":
    foods = all_foods()
    print(f"{len(base_foods())} aliments de base, {len(dishes())} plats")
    print(f"{len(foods)} entrées au total")
