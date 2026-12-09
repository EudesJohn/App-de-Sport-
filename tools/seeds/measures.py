"""Mesures usuelles : libellés français et poids en grammes.

Les poids sont des ordres de grandeur de cuisine ouest-africaine (bol de
250 ml, louche de 100 ml, cuillère à soupe de 15 ml). Ils sont volontairement
arrondis : l'utilisateur n'a pas de balance (§1.1), donc la mesure usuelle est
la seule unité qui compte.
"""

CUIL_SOUPE = "cuillère à soupe"
CUIL_CAFE = "cuillère à café"
LOUCHE = "louche"
BOL = "bol"
TASSE = "tasse"
MORCEAU = "morceau"
POIGNEE = "poignée"
VERRE = "verre"
PART = "part"
SACHET = "sachet"
TRANCHE = "tranche"
ASSIETTE = "assiette"

# Slug stable utilisé en base (colonne `unite`) : jamais traduit, jamais affiché.
UNIT_SLUGS = {
    CUIL_SOUPE: "cuillere_soupe",
    CUIL_CAFE: "cuillere_cafe",
    LOUCHE: "louche",
    BOL: "bol",
    TASSE: "tasse",
    MORCEAU: "morceau",
    POIGNEE: "poignee",
    VERRE: "verre",
    PART: "part",
    SACHET: "sachet",
    TRANCHE: "tranche",
    ASSIETTE: "assiette",
}

SLUG_UNITS = {slug: label for label, slug in UNIT_SLUGS.items()}

# Un preset = liste de (unité, grammes pour une unité).
MEASURE_PRESETS = {
    # Graines et farines sèches (riz cru, farine de maïs, gari…).
    "grain": [(CUIL_SOUPE, 15), (BOL, 200), (TASSE, 150), (SACHET, 500)],
    # Tubercules frais (igname, manioc, patate douce…).
    "tuber": [(MORCEAU, 150), (TRANCHE, 80), (BOL, 250)],
    # Aliments cuits servis en portion (riz cuit, pâte, attiéké…).
    "cooked": [(CUIL_SOUPE, 25), (LOUCHE, 100), (BOL, 250), (TASSE, 200)],
    # Légumes frais entiers.
    "legume": [(POIGNEE, 30), (MORCEAU, 60), (BOL, 100)],
    # Feuilles et légumes-feuilles (bol peu dense).
    "leaf": [(POIGNEE, 25), (BOL, 60)],
    # Sauces et bouillons.
    "sauce": [(CUIL_SOUPE, 20), (LOUCHE, 60), (BOL, 250)],
    # Huiles et corps gras : 1 cuillère à soupe ≈ 13 g ≈ 117 kcal.
    "fat": [(CUIL_CAFE, 4.5), (CUIL_SOUPE, 13), (LOUCHE, 30), (VERRE, 200)],
    # Viandes, poissons, abats.
    "protein": [(MORCEAU, 50), (PART, 100)],
    # Œufs.
    "egg": [(MORCEAU, 50)],
    # Laits et produits laitiers.
    "dairy": [(CUIL_SOUPE, 20), (VERRE, 250), (TASSE, 200)],
    # Fruits.
    "fruit": [(MORCEAU, 120), (TRANCHE, 50), (POIGNEE, 60)],
    # Boissons.
    "drink": [(VERRE, 250), (TASSE, 200)],
    # Sucres et douceurs.
    "sugar": [(CUIL_CAFE, 5), (CUIL_SOUPE, 15), (SACHET, 10)],
    # Condiments, épices, poudres.
    "condiment": [(CUIL_CAFE, 3), (CUIL_SOUPE, 10)],
    # Pâtes d'arachide, de tomate…
    "paste": [(CUIL_CAFE, 5), (CUIL_SOUPE, 16), (LOUCHE, 30)],
    # Pain.
    "bread": [(TRANCHE, 30), (PART, 60), (MORCEAU, 100)],
    # Fruits à coque et arachides.
    "nuts": [(CUIL_SOUPE, 15), (POIGNEE, 30), (BOL, 150)],
    # Snacks et biscuits.
    "snack": [(MORCEAU, 20), (SACHET, 40), (PART, 40)],
    # Plats composés servis (pâte + sauce, atassi…).
    "dish": [(LOUCHE, 100), (BOL, 250), (PART, 250), (ASSIETTE, 350)],
}
