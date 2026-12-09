-- =============================================================================
-- NutriSnap — schéma SQLite local (référence Drift), version 1
--
-- Ce fichier est la référence lisible du schéma embarqué. Les définitions
-- Drift (app/lib/data/local/tables.dart) doivent rester strictement alignées ;
-- un test de l'étape 3 compare les colonnes des deux.
--
-- Règles :
--   * Tout est local : aucune table ne dépend du réseau pour fonctionner.
--   * Les dates sont stockées en TEXT ISO-8601 UTC (Drift) ou INTEGER ms.
--   * Les calories des lignes de repas sont FIGÉES (snapshot) : une mise à jour
--     du catalogue ne réécrit jamais l'historique.
--   * `outbox` est la file d'attente de synchronisation vers Supabase.
-- =============================================================================

PRAGMA user_version = 2;
PRAGMA foreign_keys = ON;

-- -----------------------------------------------------------------------------
-- Profil (une seule ligne : l'appareil appartient à un utilisateur)
-- -----------------------------------------------------------------------------
CREATE TABLE profils (
  id                     TEXT    PRIMARY KEY,          -- UUID (même que Supabase)
  nom                    TEXT    NOT NULL DEFAULT '',
  sexe                   TEXT    NOT NULL CHECK (sexe IN ('femme', 'homme')),
  age_ans                INTEGER NOT NULL CHECK (age_ans >= 18 AND age_ans <= 120),
  taille_cm              REAL    NOT NULL CHECK (taille_cm BETWEEN 100 AND 230),
  poids_kg               REAL    NOT NULL CHECK (poids_kg BETWEEN 30 AND 350),
  poids_cible_kg         REAL    NOT NULL CHECK (poids_cible_kg BETWEEN 30 AND 350),
  niveau_activite        TEXT    NOT NULL CHECK (niveau_activite IN ('sedentaire', 'legere', 'moderee')),
  rythme_kg_semaine      REAL    NOT NULL DEFAULT 0.5 CHECK (rythme_kg_semaine BETWEEN 0.25 AND 1),
  objectif_kcal          REAL    NOT NULL CHECK (objectif_kcal >= 1200),
  besoin_entretien_kcal  REAL    NOT NULL,
  mb_kcal                REAL    NOT NULL,
  enceinte_allaitante    INTEGER NOT NULL DEFAULT 0 CHECK (enceinte_allaitante IN (0, 1)),
  maladie_chronique      INTEGER NOT NULL DEFAULT 0 CHECK (maladie_chronique IN (0, 1)),
  consentement_le        TEXT,
  onboarding_termine     INTEGER NOT NULL DEFAULT 0 CHECK (onboarding_termine IN (0, 1)),
  cree_le                TEXT    NOT NULL,
  updated_at             TEXT    NOT NULL,
  a_synchroniser         INTEGER NOT NULL DEFAULT 1 CHECK (a_synchroniser IN (0, 1))
);

-- -----------------------------------------------------------------------------
-- Catalogue d'aliments (≥ 150 aliments + 50 plats + aliments personnalisés)
-- -----------------------------------------------------------------------------
CREATE TABLE aliments (
  id              TEXT    PRIMARY KEY,                 -- identifiant stable ex. 'riz_blanc_cuit'
  nom             TEXT    NOT NULL,
  categorie       TEXT    NOT NULL,
  kcal_100g       REAL    NOT NULL CHECK (kcal_100g >= 0),
  proteines_100g  REAL    NOT NULL DEFAULT 0 CHECK (proteines_100g >= 0),
  glucides_100g   REAL    NOT NULL DEFAULT 0 CHECK (glucides_100g >= 0),
  lipides_100g    REAL    NOT NULL DEFAULT 0 CHECK (lipides_100g >= 0),
  est_plat        INTEGER NOT NULL DEFAULT 0 CHECK (est_plat IN (0, 1)),
  est_personnalise INTEGER NOT NULL DEFAULT 0 CHECK (est_personnalise IN (0, 1)),
  synonymes       TEXT    NOT NULL DEFAULT '',         -- séparés par '|'
  source          TEXT    NOT NULL DEFAULT 'nutrisnap',
  version         INTEGER NOT NULL DEFAULT 1
);

CREATE INDEX idx_aliments_categorie ON aliments (categorie);
CREATE INDEX idx_aliments_nom       ON aliments (nom);
CREATE INDEX idx_aliments_perso     ON aliments (est_personnalise);

-- -----------------------------------------------------------------------------
-- Mesures usuelles (1 cuillère à soupe d'huile = 13 g ; 1 bol de riz = 250 g…)
-- -----------------------------------------------------------------------------
CREATE TABLE mesures (
  id          TEXT    PRIMARY KEY,
  aliment_id  TEXT    NOT NULL REFERENCES aliments (id) ON DELETE CASCADE,
  unite       TEXT    NOT NULL CHECK (unite IN (
                'cuillere_soupe', 'cuillere_cafe', 'louche', 'bol', 'tasse',
                'poignee', 'morceau', 'part', 'verre', 'tranche', 'sachet',
                'assiette', 'portion')),
  libelle     TEXT    NOT NULL,
  quantite    REAL    NOT NULL DEFAULT 1 CHECK (quantite > 0),
  grammes     REAL    NOT NULL CHECK (grammes > 0),
  UNIQUE (aliment_id, unite)
);

CREATE INDEX idx_mesures_aliment ON mesures (aliment_id);

-- -----------------------------------------------------------------------------
-- Recettes guidées
-- -----------------------------------------------------------------------------
CREATE TABLE recettes (
  id             TEXT    PRIMARY KEY,
  nom            TEXT    NOT NULL,
  description    TEXT    NOT NULL DEFAULT '',
  parts          INTEGER NOT NULL CHECK (parts BETWEEN 1 AND 50),
  portion_texte  TEXT    NOT NULL DEFAULT '1 part',
  temps_minutes  INTEGER NOT NULL DEFAULT 0 CHECK (temps_minutes >= 0),
  etapes_json    TEXT    NOT NULL DEFAULT '[]',        -- JSON array de textes
  tags           TEXT    NOT NULL DEFAULT '',
  version_recette TEXT,                                -- recette riche si allégée
  est_favorite   INTEGER NOT NULL DEFAULT 0 CHECK (est_favorite IN (0, 1)),
  version        INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE recette_ingredients (
  id          TEXT    PRIMARY KEY,
  recette_id  TEXT    NOT NULL REFERENCES recettes (id) ON DELETE CASCADE,
  aliment_id  TEXT    NOT NULL REFERENCES aliments (id),
  quantite    REAL    NOT NULL CHECK (quantite > 0),
  unite       TEXT    NOT NULL,
  note        TEXT
);

CREATE INDEX idx_recette_ingredients_recette ON recette_ingredients (recette_id);

-- Liste de courses (F3.7)
CREATE TABLE liste_courses (
  id          TEXT    PRIMARY KEY,
  aliment_id  TEXT    NOT NULL REFERENCES aliments (id),
  unite       TEXT    NOT NULL,
  quantite    REAL    NOT NULL CHECK (quantite > 0),
  coche       INTEGER NOT NULL DEFAULT 0 CHECK (coche IN (0, 1)),
  cree_le     TEXT    NOT NULL
);

-- -----------------------------------------------------------------------------
-- Mes vivres (garde-manger) — « Que cuisiner avec ce que j'ai »
-- -----------------------------------------------------------------------------
CREATE TABLE garde_manger (
  id            TEXT    PRIMARY KEY,                 -- UUID client
  aliment_id    TEXT    REFERENCES aliments (id) ON DELETE SET NULL,
  aliment_nom   TEXT    NOT NULL DEFAULT '',         -- saisie libre si aliment_id NULL
  quantite      REAL    CHECK (quantite IS NULL OR quantite > 0),
  unite         TEXT    CHECK (unite IS NULL OR unite IN (
                  'cuillere_soupe', 'cuillere_cafe', 'louche', 'bol', 'tasse',
                  'poignee', 'morceau', 'part', 'verre', 'tranche', 'sachet',
                  'assiette', 'portion', 'gramme')),
  prioritaire   INTEGER NOT NULL DEFAULT 0 CHECK (prioritaire IN (0, 1)),
  peremption_le TEXT,
  cree_le       TEXT    NOT NULL,
  updated_at    TEXT    NOT NULL,
  supprime_le   TEXT,
  a_synchroniser INTEGER NOT NULL DEFAULT 1 CHECK (a_synchroniser IN (0, 1)),
  CHECK (aliment_id IS NOT NULL OR length(aliment_nom) > 0)
);

CREATE UNIQUE INDEX idx_garde_manger_aliment
  ON garde_manger (aliment_id)
  WHERE supprime_le IS NULL AND aliment_id IS NOT NULL;

-- Cache des scores de correspondance. Jamais synchronisé : dépend du catalogue
-- local et du garde-manger du moment. `empreinte_garde_manger` permet de savoir
-- si le cache est encore valable (hash du contenu du garde-manger).
CREATE TABLE correspondances_recettes (
  recette_id             TEXT PRIMARY KEY REFERENCES recettes (id) ON DELETE CASCADE,
  score                  REAL NOT NULL CHECK (score BETWEEN 0 AND 100),
  statut                 TEXT NOT NULL CHECK (statut IN ('realisable', 'presque', 'non')),
  manquants_json         TEXT NOT NULL DEFAULT '[]',
  kcal_par_part          REAL,
  calcule_le             TEXT NOT NULL,
  empreinte_garde_manger TEXT NOT NULL
);

CREATE INDEX idx_correspondances_score ON correspondances_recettes (score DESC);

-- -----------------------------------------------------------------------------
-- Journal alimentaire
-- -----------------------------------------------------------------------------
CREATE TABLE repas (
  id              TEXT    PRIMARY KEY,                 -- UUID généré côté client
  date_jour       TEXT    NOT NULL,                    -- 'YYYY-MM-DD' (heure locale)
  type_repas      TEXT    NOT NULL CHECK (type_repas IN (
                    'petit_dejeuner', 'dejeuner', 'diner', 'collation')),
  source          TEXT    NOT NULL CHECK (source IN (
                    'photo', 'recette', 'manuel', 'mode_leger')),
  total_kcal      REAL    NOT NULL DEFAULT 0 CHECK (total_kcal >= 0),
  note            TEXT,
  cree_le         TEXT    NOT NULL,
  updated_at      TEXT    NOT NULL,
  supprime_le     TEXT,                                -- soft delete pour la sync
  a_synchroniser  INTEGER NOT NULL DEFAULT 1 CHECK (a_synchroniser IN (0, 1))
);

CREATE INDEX idx_repas_jour ON repas (date_jour DESC);

CREATE TABLE repas_lignes (
  id            TEXT    PRIMARY KEY,
  repas_id      TEXT    NOT NULL REFERENCES repas (id) ON DELETE CASCADE,
  aliment_id    TEXT,                                  -- peut être NULL (aliment supprimé)
  aliment_nom   TEXT    NOT NULL,
  grammes       REAL    NOT NULL CHECK (grammes > 0),
  unite         TEXT,
  quantite      REAL,
  kcal          REAL    NOT NULL CHECK (kcal >= 0),    -- snapshot calculé localement
  proteines_g   REAL    NOT NULL DEFAULT 0 CHECK (proteines_g >= 0),
  glucides_g    REAL    NOT NULL DEFAULT 0 CHECK (glucides_g >= 0),
  lipides_g     REAL    NOT NULL DEFAULT 0 CHECK (lipides_g >= 0),
  cree_le       TEXT    NOT NULL
);

CREATE INDEX idx_repas_lignes_repas ON repas_lignes (repas_id);

-- -----------------------------------------------------------------------------
-- Suivi
-- -----------------------------------------------------------------------------
CREATE TABLE suivi_poids (
  id          TEXT    PRIMARY KEY,
  date_jour   TEXT    NOT NULL UNIQUE,
  poids_kg    REAL    NOT NULL CHECK (poids_kg BETWEEN 30 AND 350),
  cree_le     TEXT    NOT NULL,
  a_synchroniser INTEGER NOT NULL DEFAULT 1 CHECK (a_synchroniser IN (0, 1))
);

CREATE TABLE suivi_eau (
  id              TEXT    PRIMARY KEY,
  date_jour       TEXT    NOT NULL UNIQUE,
  verres          INTEGER NOT NULL DEFAULT 0 CHECK (verres BETWEEN 0 AND 40),
  updated_at      TEXT    NOT NULL,
  a_synchroniser  INTEGER NOT NULL DEFAULT 1 CHECK (a_synchroniser IN (0, 1))
);

CREATE TABLE activite_marche (
  id             TEXT    PRIMARY KEY,
  date_jour      TEXT    NOT NULL,
  pas            INTEGER NOT NULL DEFAULT 0 CHECK (pas >= 0),
  minutes        INTEGER NOT NULL DEFAULT 0 CHECK (minutes BETWEEN 0 AND 600),
  kcal_brulees   REAL    NOT NULL DEFAULT 0 CHECK (kcal_brulees >= 0),
  compensation   INTEGER NOT NULL DEFAULT 0 CHECK (compensation IN (0, 1)),
  cree_le        TEXT    NOT NULL,
  a_synchroniser INTEGER NOT NULL DEFAULT 1 CHECK (a_synchroniser IN (0, 1))
);

CREATE INDEX idx_marche_jour ON activite_marche (date_jour DESC);

-- -----------------------------------------------------------------------------
-- IA : cache local, quota local, paramètres
-- -----------------------------------------------------------------------------
CREATE TABLE analyses_cache (
  id            TEXT    PRIMARY KEY,
  photo_hash    TEXT    NOT NULL UNIQUE,               -- SHA-256 photo compressée
  plat_hash     TEXT,
  plat_nom      TEXT,
  confiance     REAL    CHECK (confiance BETWEEN 0 AND 1),
  analyse_json  TEXT    NOT NULL,                      -- ingrédients + portions, sans kcal
  sauce         TEXT    CHECK (sauce IN ('legere', 'moyenne', 'grasse', 'aucune')),
  source_mode   TEXT    NOT NULL CHECK (source_mode IN ('gemini', 'mlkit', 'manuel', 'cache')),
  cree_le       TEXT    NOT NULL,
  expire_le     TEXT    NOT NULL
);

CREATE INDEX idx_analyses_plat ON analyses_cache (plat_hash);

CREATE TABLE quotas_locaux (
  jour       TEXT    PRIMARY KEY,                      -- 'YYYY-MM-DD'
  analyses   INTEGER NOT NULL DEFAULT 0 CHECK (analyses >= 0),
  limite     INTEGER NOT NULL DEFAULT 3 CHECK (limite > 0)
);

CREATE TABLE preferences (
  cle     TEXT PRIMARY KEY,
  valeur  TEXT NOT NULL
);

-- -----------------------------------------------------------------------------
-- Synchronisation : file d'attente et métadonnées
-- -----------------------------------------------------------------------------
CREATE TABLE outbox (
  id          TEXT    PRIMARY KEY,
  table_cible TEXT    NOT NULL CHECK (table_cible IN (
                'profils', 'repas', 'repas_lignes', 'suivi_poids', 'suivi_eau',
                'activite_marche', 'garde_manger')),
  operation   TEXT    NOT NULL CHECK (operation IN ('upsert', 'delete')),
  payload     TEXT    NOT NULL,                        -- JSON de la ligne
  cree_le     TEXT    NOT NULL,
  tentatives  INTEGER NOT NULL DEFAULT 0,
  dernier_essai TEXT
);

CREATE INDEX idx_outbox_cree ON outbox (cree_le);

CREATE TABLE meta (
  cle     TEXT PRIMARY KEY,
  valeur  TEXT NOT NULL
);

INSERT INTO meta (cle, valeur) VALUES
  ('schema_version', '1'),
  ('catalogue_version', '0'),
  ('dernier_sync', '');
