CREATE DATABASE IF NOT EXISTS honey_vehicules
    CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE honey_vehicules;
SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 1. TABLES DE RÉFÉRENCE
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS type_vehicule (
    id_type_vehicule INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    libelle          VARCHAR(60) NOT NULL UNIQUE,   -- ex : 4x4, Minibus
    description      VARCHAR(255)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS marque (
    id_marque        INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    nom              VARCHAR(60) NOT NULL UNIQUE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS periode (
    id_periode      INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    libelle         VARCHAR(80) NOT NULL UNIQUE,
    date_debut      DATE NOT NULL,
    date_fin        DATE NOT NULL,
    CONSTRAINT ck_periode_dates CHECK (date_fin >= date_debut),
    INDEX idx_periode_dates (date_debut, date_fin)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 2. LOUEURS ET FLOTTE
-- ---------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS loueur (
    id_loueur        INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    nom              VARCHAR(150) NOT NULL UNIQUE,
    contact_nom      VARCHAR(120),
    telephone        VARCHAR(30),
    email            VARCHAR(150),
    ville            VARCHAR(100),
    adresse          VARCHAR(255),
    est_archive      BOOLEAN   NOT NULL DEFAULT FALSE,   -- archivage logique
    -- NULL explicite : sans cela, MySQL/MariaDB peuvent remplir automatiquement
    -- le premier TIMESTAMP avec la date du jour à la création de la ligne.
    date_archivage   TIMESTAMP NULL DEFAULT NULL,
    date_creation    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    date_modification TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Code externe : format VEH- suivi d'un suffixe numérique croissant sur au moins
-- 3 chiffres (ex. VEH-001). L'attribuer explicitement, le garder stable et ne
-- jamais le réutiliser. Pour les imports concurrents, sérialiser l'attribution
-- via une séquence ou un allocateur ; ne pas utiliser MAX()+1 sans verrou.
-- Le format et l'unicité sont vérifiés par la base ; chaque nouvel enregistrement
-- doit donc recevoir son code avant insertion.
CREATE TABLE IF NOT EXISTS vehicule (
    id_vehicule      INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    code_externe     VARCHAR(30) NOT NULL UNIQUE,   -- code de référence dans le système de cotation
    id_loueur        INT NOT NULL,
    id_type_vehicule INT NOT NULL,
    id_marque        INT NOT NULL,
    modele           VARCHAR(80) NOT NULL,
    immatriculation  VARCHAR(20) NOT NULL UNIQUE,
    annee            SMALLINT CHECK (annee BETWEEN 1990 AND 2100),
    nb_places        SMALLINT NOT NULL CHECK (nb_places > 0),
    transmission     VARCHAR(12) NOT NULL DEFAULT 'MANUELLE'
                     CHECK (transmission IN ('MANUELLE','AUTOMATIQUE')),
    carburant        VARCHAR(12) NOT NULL DEFAULT 'DIESEL'
                     CHECK (carburant IN ('DIESEL','ESSENCE','HYBRIDE','ELECTRIQUE')),
    -- Caractéristiques techniques (critères de recherche)
    consommation_l100 NUMERIC(4,1) CHECK (consommation_l100 IS NULL OR consommation_l100 > 0), -- L/100 km, NULL si électrique
    cylindree_cc      SMALLINT     CHECK (cylindree_cc IS NULL OR cylindree_cc > 0),
    puissance_cv      SMALLINT     CHECK (puissance_cv IS NULL OR puissance_cv > 0),
    quatre_x_quatre   BOOLEAN NOT NULL DEFAULT FALSE,    -- transmission intégrale
    volume_coffre_l   SMALLINT     CHECK (volume_coffre_l IS NULL OR volume_coffre_l >= 0),
    climatisation    BOOLEAN NOT NULL DEFAULT TRUE,
    avec_chauffeur   BOOLEAN NOT NULL DEFAULT TRUE,
    est_archive      BOOLEAN NOT NULL DEFAULT FALSE,
    date_archivage   TIMESTAMP NULL DEFAULT NULL,
    date_creation    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    date_modification TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT fk_vehicule_loueur FOREIGN KEY (id_loueur) REFERENCES loueur(id_loueur),
    CONSTRAINT fk_vehicule_type FOREIGN KEY (id_type_vehicule) REFERENCES type_vehicule(id_type_vehicule),
    CONSTRAINT fk_vehicule_marque FOREIGN KEY (id_marque) REFERENCES marque(id_marque),
    CONSTRAINT ck_vehicule_code_externe CHECK (code_externe REGEXP '^VEH-[0-9]{3,}$'),
    INDEX idx_vehicule_loueur (id_loueur),
    INDEX idx_vehicule_type   (id_type_vehicule),
    INDEX idx_vehicule_marque (id_marque),
    INDEX idx_vehicule_places (nb_places),
    INDEX idx_vehicule_conso  (consommation_l100)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Grille tarifaire : un prix journalier par véhicule et par période
CREATE TABLE IF NOT EXISTS tarif_location (
    id_tarif         INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_vehicule      INT NOT NULL,
    id_periode       INT NOT NULL,
    prix_jour        NUMERIC(12,2) NOT NULL CHECK (prix_jour >= 0),
    devise           CHAR(3) NOT NULL DEFAULT 'EUR' CHECK (devise IN ('EUR','USD','MGA')),
    km_inclus        INT CHECK (km_inclus IS NULL OR km_inclus >= 0),  -- NULL = illimité
    CONSTRAINT uq_tarif_location UNIQUE (id_vehicule, id_periode),
    CONSTRAINT fk_tarif_location_vehicule FOREIGN KEY (id_vehicule) REFERENCES vehicule(id_vehicule) ON DELETE CASCADE,
    CONSTRAINT fk_tarif_location_periode FOREIGN KEY (id_periode) REFERENCES periode(id_periode),
    INDEX idx_tarif_periode (id_periode)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Périodes pendant lesquelles un véhicule n'est pas louable
-- (entretien, location déjà engagée hors système, etc.)
-- La contrainte uq_indispo évite de dupliquer la même indisponibilité
-- si le script est relancé.
CREATE TABLE IF NOT EXISTS indisponibilite (
    id_indisponibilite INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_vehicule      INT NOT NULL,
    date_debut       DATE NOT NULL,
    date_fin         DATE NOT NULL,
    motif            VARCHAR(150),
    CONSTRAINT ck_indispo_dates CHECK (date_fin >= date_debut),
    CONSTRAINT uq_indispo UNIQUE (id_vehicule, date_debut, date_fin),
    CONSTRAINT fk_indisponibilite_vehicule FOREIGN KEY (id_vehicule) REFERENCES vehicule(id_vehicule) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 3. JEU DE DONNÉES DE TEST (loueurs et immatriculations fictifs)
--    INSERT IGNORE + identifiants explicites : relançable sans doublons.
-- ---------------------------------------------------------------------
INSERT IGNORE INTO type_vehicule (id_type_vehicule, libelle, description) VALUES
 (1, 'Citadine',         'Petit véhicule urbain'),
 (2, 'Berline',          'Véhicule routier confortable'),
 (3, 'SUV / Crossover',  'Véhicule surélevé, usage mixte route et piste'),
 (4, '4x4',              'Tout-terrain pour pistes et parcs nationaux'),
 (5, 'Minibus',          'Transport de groupe, 10 à 18 places'),
 (6, 'Bus',              'Autocar grande capacité');

INSERT IGNORE INTO periode (id_periode, libelle, date_debut, date_fin) VALUES
 (1, 'Haute saison 2026',      '2026-07-01', '2026-12-14'),
 (2, 'Fêtes de fin d''année',  '2026-12-15', '2027-01-05'),
 (3, 'Basse saison 2027',      '2027-01-06', '2027-05-31'),
 (4, 'Haute saison 2027',      '2027-06-01', '2027-12-14');

INSERT IGNORE INTO loueur (id_loueur, nom, contact_nom, telephone, email, ville, adresse) VALUES
 (1, 'Mada 4x4 Location',      'Contact Tana',      '+261 34 00 000 01', 'resa@mada4x4.example',          'Antananarivo', 'Ivandry, Antananarivo'),
 (2, 'Nosy Be Rent',           'Contact Nosy Be',   '+261 34 00 000 02', 'info@nosyberent.example',       'Nosy Be',      'Hell-Ville, Nosy Be'),
 (3, 'Route du Sud Voyages',   'Contact Toliara',   '+261 34 00 000 03', 'contact@routedusud.example',    'Toliara',      'Centre-ville, Toliara'),
 (4, 'Hauts Plateaux Cars',    'Contact Antsirabe', '+261 34 00 000 04', 'booking@hautsplateaux.example', 'Antsirabe',    'Route nationale 7, Antsirabe'),
 (5, 'Tana Premium Cars',      'Contact Premium',   '+261 34 00 000 05', 'vip@tanapremium.example',       'Antananarivo', 'Analakely, Antananarivo');

INSERT IGNORE INTO marque (id_marque, nom) VALUES
 (1, 'Toyota'), (2, 'Suzuki'), (3, 'Hyundai'), (4, 'Mitsubishi'), (5, 'Renault');

-- Consommations mixtes indicatives (L/100 km), données fictives de test
-- (id, code, loueur, type, marque, modèle, immat., année, places, boîte, carburant,
--  conso, cylindrée, CV, 4x4, coffre, clim, chauffeur)
INSERT IGNORE INTO vehicule (id_vehicule, code_externe, id_loueur, id_type_vehicule, id_marque, modele, immatriculation, annee, nb_places,
                             transmission, carburant, consommation_l100, cylindree_cc, puissance_cv, quatre_x_quatre,
                             volume_coffre_l, climatisation, avec_chauffeur) VALUES
 ( 1, 'VEH-001', 1, 4, 1, 'Land Cruiser 78',   '1101 TAA', 2019, 7,  'MANUELLE',    'DIESEL',  12.5, 4500, 202, TRUE,  600, TRUE, TRUE),
 ( 2, 'VEH-002', 1, 4, 1, 'Hilux Double Cab',  '1102 TAA', 2020, 5,  'MANUELLE',    'DIESEL',   9.0, 2800, 204, TRUE,  500, TRUE, TRUE),
 ( 3, 'VEH-003', 1, 4, 1, 'Land Cruiser Prado','1103 TAA', 2018, 7,  'AUTOMATIQUE', 'DIESEL',   9.5, 2800, 177, TRUE,  550, TRUE, TRUE),
 ( 4, 'VEH-004', 2, 4, 2, 'Jimny',             '2201 TBB', 2021, 4,  'MANUELLE',    'ESSENCE',  7.5, 1500, 102, TRUE,  200, TRUE, FALSE),
 ( 5, 'VEH-005', 2, 2, 3, 'Accent',            '2202 TBB', 2022, 5,  'MANUELLE',    'ESSENCE',  6.5, 1400,  99, FALSE, 450, TRUE, FALSE),
 ( 6, 'VEH-006', 3, 4, 4, 'L200',              '3301 TCC', 2019, 5,  'MANUELLE',    'DIESEL',   9.0, 2400, 181, TRUE,  500, TRUE, TRUE),
 ( 7, 'VEH-007', 3, 5, 1, 'Hiace',             '3302 TCC', 2018, 15, 'MANUELLE',    'DIESEL',  10.0, 2800, 177, FALSE, 800, TRUE, TRUE),
 ( 8, 'VEH-008', 4, 5, 1, 'Hiace Commuter',    '4401 TDD', 2020, 14, 'MANUELLE',    'DIESEL',  10.5, 2800, 177, FALSE, 750, TRUE, TRUE),
 ( 9, 'VEH-009', 4, 3, 5, 'Duster',            '4402 TDD', 2021, 5,  'MANUELLE',    'DIESEL',   6.0, 1500, 115, TRUE,  445, TRUE, TRUE),
 (10, 'VEH-010', 5, 2, 1, 'Camry',             '5501 TEE', 2022, 4,  'AUTOMATIQUE', 'HYBRIDE',  4.8, 2500, 218, FALSE, 500, TRUE, TRUE),
 (11, 'VEH-011', 5, 4, 1, 'Fortuner',          '5502 TEE', 2021, 7,  'AUTOMATIQUE', 'DIESEL',   8.5, 2800, 204, TRUE,  500, TRUE, TRUE);

-- Prix de base (EUR/jour) x coefficient de période
-- INSERT IGNORE + contrainte uq_tarif_location : aucune ligne en double à la relance.
INSERT IGNORE INTO tarif_location (id_vehicule, id_periode, prix_jour, devise, km_inclus)
SELECT b.id_vehicule,
       p.id_periode,
       ROUND(b.prix_base * CASE p.id_periode
                               WHEN 1 THEN 1.00
                               WHEN 2 THEN 1.25
                               WHEN 3 THEN 0.85
                               WHEN 4 THEN 1.00
                           END, 2),
       'EUR',
       b.km_inclus
FROM (
    SELECT 1 AS id_vehicule, 110.00 AS prix_base, 150 AS km_inclus
    UNION ALL SELECT 2, 95.00, 150
    UNION ALL SELECT 3, 125.00, 150
    UNION ALL SELECT 4, 55.00, 100
    UNION ALL SELECT 5, 40.00, 100
    UNION ALL SELECT 6, 100.00, 150
    UNION ALL SELECT 7, 130.00, 200
    UNION ALL SELECT 8, 120.00, 200
    UNION ALL SELECT 9, 70.00, 120
    UNION ALL SELECT 10, 90.00, 120
    UNION ALL SELECT 11, 135.00, NULL
) AS b
CROSS JOIN periode p;

INSERT IGNORE INTO indisponibilite (id_indisponibilite, id_vehicule, date_debut, date_fin, motif) VALUES
 (1,  1, '2026-11-10', '2026-11-20', 'Entretien annuel'),
 (2,  7, '2026-12-20', '2027-01-03', 'Location groupe en cours'),
 (3, 11, '2026-11-05', '2026-11-08', 'Contrôle technique');

-- ---------------------------------------------------------------------
-- 4. VUE DE RECHERCHE (point d'entrée pour le système de cotation)
--    Une ligne = un véhicule x une période tarifaire.
--    CREATE OR REPLACE VIEW : sans risque pour les données.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_recherche_vehicule AS
SELECT v.id_vehicule,
       v.code_externe     AS code_vehicule,
       l.id_loueur,
       l.nom              AS loueur,
       l.ville            AS ville_loueur,
       tv.libelle         AS type_vehicule,
       m.nom              AS marque,
       v.modele,
       v.immatriculation,
       v.annee,
       v.nb_places,
       v.transmission,
       v.carburant,
       v.consommation_l100,
       v.cylindree_cc,
       v.puissance_cv,
       v.quatre_x_quatre,
       v.volume_coffre_l,
       v.climatisation,
       v.avec_chauffeur,
       p.id_periode,
       p.libelle          AS periode,
       p.date_debut,
       p.date_fin,
       t.prix_jour,
       t.devise,
       t.km_inclus
FROM vehicule v
JOIN loueur          l  ON l.id_loueur = v.id_loueur AND NOT l.est_archive
JOIN type_vehicule   tv ON tv.id_type_vehicule = v.id_type_vehicule
JOIN marque          m  ON m.id_marque = v.id_marque
JOIN tarif_location  t  ON t.id_vehicule = v.id_vehicule
JOIN periode         p  ON p.id_periode = t.id_periode
WHERE NOT v.est_archive;

-- ---------------------------------------------------------------------
-- 5. RECHERCHE MULTICRITÈRES
--    Tous les paramètres sont optionnels : NULL = critère ignoré.
--    Si p_date_debut / p_date_fin sont fournis, la procédure applique le tarif
--    de la période du départ et exclut les véhicules indisponibles.
--    Appelable avec CALL depuis phpMyAdmin ou le système de cotation.
--    (Le DROP PROCEDURE ne touche que cette procédure, jamais les données.)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS fn_rechercher_vehicules;
DELIMITER $$
CREATE PROCEDURE fn_rechercher_vehicules(
    IN p_marque         VARCHAR(60),   -- ex : 'Toyota'
    IN p_type_vehicule  VARCHAR(60),   -- ex : '4x4'
    IN p_places_min     SMALLINT,
    IN p_conso_max      DECIMAL(4,1),  -- L/100 km maximum
    IN p_carburant      VARCHAR(12),   -- DIESEL, ESSENCE, HYBRIDE, ELECTRIQUE
    IN p_transmission   VARCHAR(12),   -- MANUELLE, AUTOMATIQUE
    IN p_quatre_x_quatre BOOLEAN,
    IN p_avec_chauffeur BOOLEAN,
    IN p_loueur         VARCHAR(150),
    IN p_date_debut     DATE,
    IN p_date_fin       DATE,
    IN p_prix_max       DECIMAL(12,2)  -- prix journalier maximum
)
BEGIN
    IF p_date_debut IS NOT NULL AND p_date_fin IS NOT NULL AND p_date_fin < p_date_debut THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'La date de fin doit être égale ou postérieure à la date de début.';
    END IF;

    IF p_date_debut IS NOT NULL AND p_date_fin IS NULL THEN
        SET p_date_fin = p_date_debut;
    END IF;

    IF p_date_fin IS NOT NULL AND p_date_debut IS NULL THEN
        SET p_date_debut = p_date_fin;
    END IF;

    SELECT *
      FROM v_recherche_vehicule r
     WHERE (p_marque          IS NULL OR r.marque COLLATE utf8mb4_unicode_ci
                                              LIKE CONCAT('%', p_marque, '%') COLLATE utf8mb4_unicode_ci)
       AND (p_type_vehicule   IS NULL OR r.type_vehicule COLLATE utf8mb4_unicode_ci
                                              LIKE CONCAT('%', p_type_vehicule, '%') COLLATE utf8mb4_unicode_ci)
       AND (p_places_min      IS NULL OR r.nb_places       >= p_places_min)
       AND (p_conso_max       IS NULL OR r.consommation_l100 <= p_conso_max)
       AND (p_carburant       IS NULL OR r.carburant COLLATE utf8mb4_unicode_ci
                                              = UPPER(p_carburant) COLLATE utf8mb4_unicode_ci)
       AND (p_transmission    IS NULL OR r.transmission COLLATE utf8mb4_unicode_ci
                                              = UPPER(p_transmission) COLLATE utf8mb4_unicode_ci)
       AND (p_quatre_x_quatre IS NULL OR r.quatre_x_quatre = p_quatre_x_quatre)
       AND (p_avec_chauffeur  IS NULL OR r.avec_chauffeur  = p_avec_chauffeur)
       AND (p_loueur          IS NULL OR r.loueur COLLATE utf8mb4_unicode_ci
                                              LIKE CONCAT('%', p_loueur, '%') COLLATE utf8mb4_unicode_ci)
       AND (p_prix_max        IS NULL OR r.prix_jour       <= p_prix_max)
       AND (p_date_debut      IS NULL OR p_date_debut BETWEEN r.date_debut AND r.date_fin)
       AND (p_date_debut      IS NULL OR NOT EXISTS (
              SELECT 1 FROM indisponibilite i
               WHERE i.id_vehicule = r.id_vehicule
                 AND i.date_debut <= COALESCE(p_date_fin, p_date_debut)
                 AND i.date_fin   >= p_date_debut))
     ORDER BY r.marque, r.modele, r.date_debut;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 6. EXEMPLES DE REQUÊTES (moteur de recherche + boutons CRUD)
-- ---------------------------------------------------------------------

-- 6.1 Par consommation : véhicules de 5 places ou plus, 9 L/100 km maximum
-- CALL fn_rechercher_vehicules(NULL, NULL, 5, 9.0, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);

-- 6.2 Par marque et type : les 4x4 Toyota
-- CALL fn_rechercher_vehicules('Toyota', '4x4', NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL);

-- 6.3 Disponibilité + tarif : 4x4 avec chauffeur du 12 au 18/11/2026
-- CALL fn_rechercher_vehicules(NULL, '4x4', NULL, NULL, NULL, NULL, NULL, TRUE, NULL,
--                              '2026-11-12', '2026-11-18', NULL);

-- 6.4 Retrouver une fiche à partir du code du système de cotation
-- SELECT * FROM v_recherche_vehicule WHERE code_vehicule = 'VEH-003';

-- 6.5 CRUD
-- Ajout :
-- Attribuer le prochain code VEH-xxx disponible ; le code doit être unique.
-- INSERT INTO vehicule (code_externe, id_loueur, id_type_vehicule, id_marque, modele, immatriculation, nb_places, consommation_l100)
-- VALUES ('VEH-012', 1, 4, 1, 'Land Cruiser 200', '1104 TAA', 7, 11.0);
-- Modification :
-- UPDATE vehicule SET climatisation = TRUE WHERE id_vehicule = 4;
-- Archivage (suppression logique) :
-- UPDATE vehicule SET est_archive = TRUE, date_archivage = NOW() WHERE id_vehicule = 5;
-- Restauration :
-- UPDATE vehicule SET est_archive = FALSE, date_archivage = NULL WHERE id_vehicule = 5;
-- Suppression définitive (cascade sur tarifs et indisponibilités) :
-- DELETE FROM vehicule WHERE id_vehicule = 5;
