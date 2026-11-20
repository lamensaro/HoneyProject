CREATE DATABASE IF NOT EXISTS honey_hotel
    CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE honey_hotel;
SET NAMES utf8mb4;

-- ---------------------------------------------------------------------
-- 1. TABLES DE RÉFÉRENCE
-- ---------------------------------------------------------------------

-- Région administrative (critère de recherche n°1)
CREATE TABLE IF NOT EXISTS region (
    id_region       INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    nom             VARCHAR(100) NOT NULL UNIQUE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Ville / site touristique rattaché à une région
CREATE TABLE IF NOT EXISTS destination (
    id_destination  INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_region       INT NOT NULL,
    nom             VARCHAR(100) NOT NULL,
    pays            VARCHAR(60)  NOT NULL DEFAULT 'Madagascar',
    CONSTRAINT uq_destination UNIQUE (nom, pays),
    CONSTRAINT fk_destination_region FOREIGN KEY (id_region) REFERENCES region(id_region),
    INDEX idx_destination_reg (id_region)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Type d'établissement : nature de l'hébergement (Hôtel, Lodge, Bungalows...)
CREATE TABLE IF NOT EXISTS type_hotel (
    id_type_hotel   INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    libelle         VARCHAR(60) NOT NULL UNIQUE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Catégorie : niveau de standing / étoiles (distinct du type)
CREATE TABLE IF NOT EXISTS categorie_hotel (
    id_categorie    INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    libelle         VARCHAR(60) NOT NULL UNIQUE,
    etoiles         SMALLINT    NOT NULL CHECK (etoiles BETWEEN 1 AND 5)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS equipement (
    id_equipement   INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    libelle         VARCHAR(80) NOT NULL UNIQUE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Critères spécifiques d'une chambre (ex : vue panoramique)
CREATE TABLE IF NOT EXISTS critere_specifique (
    id_critere      INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    libelle         VARCHAR(80) NOT NULL UNIQUE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS type_chambre (
    id_type_chambre INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    libelle         VARCHAR(60) NOT NULL UNIQUE,
    capacite_std    SMALLINT    NOT NULL CHECK (capacite_std > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS saison (
    id_saison       INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    libelle         VARCHAR(80) NOT NULL UNIQUE,
    date_debut      DATE NOT NULL,
    date_fin        DATE NOT NULL,
    CONSTRAINT ck_saison_dates CHECK (date_fin >= date_debut),
    INDEX idx_saison_dates (date_debut, date_fin)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 2. HÉBERGEMENTS PARTENAIRES
-- ---------------------------------------------------------------------

-- Code externe : format HTL- suivi d'un suffixe numérique croissant sur au moins
-- 3 chiffres (ex. HTL-001). L'attribuer explicitement, le garder stable et ne
-- jamais le réutiliser. Pour les imports concurrents, sérialiser l'attribution
-- via une séquence ou un allocateur ; ne pas utiliser MAX()+1 sans verrou.
-- Le format et l'unicité sont vérifiés par la base ; chaque nouvel établissement
-- doit donc recevoir son code avant insertion.
CREATE TABLE IF NOT EXISTS hotel (
    id_hotel         INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    code_externe     VARCHAR(30) NOT NULL UNIQUE,   -- code de référence dans le système de cotation
    nom              VARCHAR(150) NOT NULL,
    id_destination   INT NOT NULL,
    id_type_hotel    INT NOT NULL,
    id_categorie     INT NOT NULL,
    adresse          VARCHAR(255),
    telephone        VARCHAR(30),
    email            VARCHAR(150),
    description      TEXT,
    est_archive      BOOLEAN   NOT NULL DEFAULT FALSE,   -- archivage logique
    -- NULL explicite : sans cela, MySQL/MariaDB peuvent remplir automatiquement
    -- le premier TIMESTAMP avec la date du jour à la création de la ligne.
    date_archivage   TIMESTAMP NULL DEFAULT NULL,
    date_creation    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    date_modification TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT uq_hotel UNIQUE (nom, id_destination),
    CONSTRAINT fk_hotel_destination FOREIGN KEY (id_destination) REFERENCES destination(id_destination),
    CONSTRAINT fk_hotel_type FOREIGN KEY (id_type_hotel) REFERENCES type_hotel(id_type_hotel),
    CONSTRAINT fk_hotel_categorie FOREIGN KEY (id_categorie) REFERENCES categorie_hotel(id_categorie),
    CONSTRAINT ck_hotel_code_externe CHECK (code_externe REGEXP '^HTL-[0-9]{3,}$'),
    INDEX idx_hotel_destination (id_destination),
    INDEX idx_hotel_categorie   (id_categorie),
    INDEX idx_hotel_type        (id_type_hotel)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Association N-N hôtel <-> équipement
CREATE TABLE IF NOT EXISTS hotel_equipement (
    id_hotel        INT NOT NULL,
    id_equipement   INT NOT NULL,
    PRIMARY KEY (id_hotel, id_equipement),
    CONSTRAINT fk_hotel_equipement_hotel FOREIGN KEY (id_hotel) REFERENCES hotel(id_hotel) ON DELETE CASCADE,
    CONSTRAINT fk_hotel_equipement_equipement FOREIGN KEY (id_equipement) REFERENCES equipement(id_equipement),
    INDEX idx_hotel_equip_equip (id_equipement)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Chambre proposée par un hôtel (catalogue, pas une chambre physique)
CREATE TABLE IF NOT EXISTS chambre_hotel (
    id_chambre_hotel INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    code_externe     VARCHAR(30) UNIQUE,   -- code de référence dans le système de cotation
    id_hotel         INT NOT NULL,
    id_type_chambre  INT NOT NULL,
    nom_commercial   VARCHAR(120) NOT NULL,
    capacite         SMALLINT NOT NULL CHECK (capacite > 0),
    nb_unites        SMALLINT NOT NULL DEFAULT 1 CHECK (nb_unites > 0),
    description      TEXT,
    est_archive      BOOLEAN NOT NULL DEFAULT FALSE,
    CONSTRAINT uq_chambre UNIQUE (id_hotel, nom_commercial),
    CONSTRAINT fk_chambre_hotel_hotel FOREIGN KEY (id_hotel) REFERENCES hotel(id_hotel) ON DELETE CASCADE,
    CONSTRAINT fk_chambre_hotel_type FOREIGN KEY (id_type_chambre) REFERENCES type_chambre(id_type_chambre),
    INDEX idx_chambre_type (id_type_chambre)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Association N-N chambre <-> critère spécifique
CREATE TABLE IF NOT EXISTS chambre_critere (
    id_chambre_hotel INT NOT NULL,
    id_critere       INT NOT NULL,
    PRIMARY KEY (id_chambre_hotel, id_critere),
    CONSTRAINT fk_chambre_critere_chambre FOREIGN KEY (id_chambre_hotel) REFERENCES chambre_hotel(id_chambre_hotel) ON DELETE CASCADE,
    CONSTRAINT fk_chambre_critere_critere FOREIGN KEY (id_critere) REFERENCES critere_specifique(id_critere),
    INDEX idx_chambre_crit_crit (id_critere)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Grille tarifaire : un prix par chambre, par saison et par formule
CREATE TABLE IF NOT EXISTS tarif (
    id_tarif         INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    id_chambre_hotel INT NOT NULL,
    id_saison        INT NOT NULL,
    formule          VARCHAR(20) NOT NULL DEFAULT 'PETIT_DEJ'
                     CHECK (formule IN ('LOGEMENT','PETIT_DEJ','DEMI_PENSION','PENSION_COMPLETE')),
    prix_nuit        NUMERIC(12,2) NOT NULL CHECK (prix_nuit >= 0),
    devise           CHAR(3) NOT NULL DEFAULT 'EUR' CHECK (devise IN ('EUR','USD','MGA')),
    CONSTRAINT uq_tarif UNIQUE (id_chambre_hotel, id_saison, formule),
    CONSTRAINT fk_tarif_chambre FOREIGN KEY (id_chambre_hotel) REFERENCES chambre_hotel(id_chambre_hotel) ON DELETE CASCADE,
    CONSTRAINT fk_tarif_saison FOREIGN KEY (id_saison) REFERENCES saison(id_saison),
    INDEX idx_tarif_saison (id_saison)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 3. JEU DE DONNÉES DE TEST (établissements fictifs)
--    INSERT IGNORE + identifiants explicites : relançable sans doublons.
--    Les lignes déjà présentes (même clé) ne sont ni modifiées ni dupliquées.
-- ---------------------------------------------------------------------
INSERT IGNORE INTO region (id_region, nom) VALUES
 (1, 'Analamanga'), (2, 'Diana'), (3, 'Menabe'), (4, 'Vatovavy-Fitovinany'),
 (5, 'Vakinankaratra'), (6, 'Analanjirofo'), (7, 'Atsimo-Andrefana');

INSERT IGNORE INTO destination (id_destination, id_region, nom) VALUES
 (1, 1, 'Antananarivo'),
 (2, 2, 'Nosy Be'),
 (3, 3, 'Morondava'),
 (4, 4, 'Ranomafana'),
 (5, 5, 'Antsirabe'),
 (6, 6, 'Sainte-Marie'),
 (7, 7, 'Ifaty');

INSERT IGNORE INTO type_hotel (id_type_hotel, libelle) VALUES
 (1, 'Hôtel'), (2, 'Lodge'), (3, 'Bungalows'), (4, 'Résidence'), (5, 'Maison d''hôtes'), (6, 'Resort');

INSERT IGNORE INTO categorie_hotel (id_categorie, libelle, etoiles) VALUES
 (1, 'Économique', 2),
 (2, 'Standard',   3),
 (3, 'Confort',    4),
 (4, 'Luxe',       5);

INSERT IGNORE INTO equipement (id_equipement, libelle) VALUES
 (1, 'Piscine'), (2, 'Wi-Fi'), (3, 'Restaurant'), (4, 'Climatisation'),
 (5, 'Spa'), (6, 'Parking'), (7, 'Accès plage'), (8, 'Navette aéroport');

INSERT IGNORE INTO critere_specifique (id_critere, libelle) VALUES
 (1, 'Vue panoramique'), (2, 'Vue mer'), (3, 'Vue jardin'),
 (4, 'Balcon / terrasse'), (5, 'Bungalow indépendant'), (6, 'Accessible PMR');

INSERT IGNORE INTO type_chambre (id_type_chambre, libelle, capacite_std) VALUES
 (1, 'Simple', 1), (2, 'Double', 2), (3, 'Twin', 2), (4, 'Triple', 3),
 (5, 'Familiale', 4), (6, 'Suite', 3), (7, 'Bungalow', 4);

INSERT IGNORE INTO saison (id_saison, libelle, date_debut, date_fin) VALUES
 (1, 'Haute saison 2026',      '2026-07-01', '2026-12-14'),
 (2, 'Fêtes de fin d''année',  '2026-12-15', '2027-01-05'),
 (3, 'Basse saison 2027',      '2027-01-06', '2027-05-31'),
 (4, 'Haute saison 2027',      '2027-06-01', '2027-12-14');

-- (id, code_externe, nom, destination, type, catégorie, adresse, tel, email, description)
INSERT IGNORE INTO hotel (id_hotel, code_externe, nom, id_destination, id_type_hotel, id_categorie, adresse, telephone, email, description) VALUES
 (1, 'HTL-001', 'Hôtel Rova Tana',        1, 1, 3, 'Haute-Ville, Antananarivo',   '+261 20 22 000 01', 'contact@rovatana.example',      'Hôtel de charme perché sur les collines de la capitale.'),
 (2, 'HTL-002', 'Résidence Ambohidahy',   1, 4, 2, 'Ambohidahy, Antananarivo',    '+261 20 22 000 02', 'resa@ambohidahy.example',       'Résidence simple, proche du centre-ville.'),
 (3, 'HTL-003', 'Baobab Beach Resort',    2, 6, 4, 'Plage d''Andilana, Nosy Be',  '+261 20 86 000 03', 'booking@baobabbeach.example',   'Resort balnéaire face au canal du Mozambique.'),
 (4, 'HTL-004', 'Lodge Ylang Ylang',      2, 2, 2, 'Ambatoloaka, Nosy Be',        '+261 20 86 000 04', 'info@ylanglodge.example',       'Bungalows dans un jardin tropical.'),
 (5, 'HTL-005', 'Baobab Lodge Menabe',    3, 2, 2, 'Allée des Baobabs, Morondava','+261 20 95 000 05', 'lodge@baobabmenabe.example',    'Lodge à proximité de l''Allée des Baobabs.'),
 (6, 'HTL-006', 'Lémuriens Lodge',        4, 2, 2, 'Entrée du parc, Ranomafana',  '+261 20 72 000 06', 'reservation@lemuriens.example', 'Lodge en lisière de forêt, idéal pour l''observation.'),
 (7, 'HTL-007', 'Hôtel Thermal Antsirabe',5, 1, 2, 'Avenue de l''Indépendance',   '+261 20 44 000 07', 'hotel@thermalantsirabe.example','Hôtel classique au centre d''Antsirabe.'),
 (8, 'HTL-008', 'Ifaty Coral Bungalows',  7, 3, 2, 'Plage d''Ifaty',              '+261 20 94 000 08', 'info@ifatycoral.example',       'Bungalows les pieds dans l''eau, lagon d''Ifaty.');

INSERT IGNORE INTO hotel_equipement (id_hotel, id_equipement) VALUES
 (1,2),(1,3),(1,4),(1,6),(1,8),
 (2,2),(2,6),
 (3,1),(3,2),(3,3),(3,4),(3,5),(3,7),(3,8),
 (4,1),(4,2),(4,3),(4,5),(4,7),
 (5,1),(5,3),(5,6),
 (6,2),(6,3),(6,6),
 (7,2),(7,3),(7,6),
 (8,1),(8,3),(8,7);

INSERT IGNORE INTO chambre_hotel (id_chambre_hotel, id_hotel, id_type_chambre, nom_commercial, capacite, nb_unites) VALUES
 ( 1, 1, 2, 'Chambre Double Confort',   2, 20),
 ( 2, 1, 6, 'Suite Panoramique',        3,  4),
 ( 3, 2, 1, 'Chambre Simple',           1,  8),
 ( 4, 2, 3, 'Chambre Twin',             2, 12),
 ( 5, 3, 2, 'Chambre Double Vue Mer',   2, 30),
 ( 6, 3, 6, 'Suite Océan',              3,  6),
 ( 7, 4, 7, 'Bungalow Jardin',          2, 10),
 ( 8, 4, 7, 'Bungalow Familial',        4,  4),
 ( 9, 5, 7, 'Bungalow Baobab',          2, 12),
 (10, 6, 2, 'Chambre Double Forêt',     2, 16),
 (11, 6, 5, 'Chambre Familiale',        4,  5),
 (12, 7, 2, 'Chambre Double',           2, 25),
 (13, 8, 7, 'Bungalow Plage',           2, 14),
 (14, 8, 7, 'Bungalow Famille Vue Mer', 4,  6);

INSERT IGNORE INTO chambre_critere (id_chambre_hotel, id_critere) VALUES
 (1,6),(2,1),(2,4),(5,2),(5,4),(6,2),(6,4),
 (7,3),(7,5),(8,3),(8,5),(9,5),(9,3),
 (10,1),(10,3),(11,3),(13,2),(13,5),(14,2),(14,5);

-- Grille tarifaire : prix de base (EUR/nuit) x coefficient saisonnier
-- INSERT IGNORE + contrainte uq_tarif : aucune ligne en double à la relance.
INSERT IGNORE INTO tarif (id_chambre_hotel, id_saison, formule, prix_nuit, devise)
SELECT b.id_chambre_hotel,
       s.id_saison,
       'PETIT_DEJ',
       ROUND(b.prix_base * CASE s.id_saison
                               WHEN 1 THEN 1.00
                               WHEN 2 THEN 1.30
                               WHEN 3 THEN 0.80
                               WHEN 4 THEN 1.00
                           END, 2),
       'EUR'
FROM (
    SELECT 1 AS id_chambre_hotel, 70.00 AS prix_base
    UNION ALL SELECT 2, 130.00
    UNION ALL SELECT 3, 28.00
    UNION ALL SELECT 4, 38.00
    UNION ALL SELECT 5, 120.00
    UNION ALL SELECT 6, 220.00
    UNION ALL SELECT 7, 150.00
    UNION ALL SELECT 8, 210.00
    UNION ALL SELECT 9, 140.00
    UNION ALL SELECT 10, 95.00
    UNION ALL SELECT 11, 140.00
    UNION ALL SELECT 12, 32.00
    UNION ALL SELECT 13, 110.00
    UNION ALL SELECT 14, 170.00
) AS b
CROSS JOIN saison s;

-- ---------------------------------------------------------------------
-- 4. VUE DE RECHERCHE (point d'entrée pour le système de cotation)
--    Une ligne = une chambre x une saison x une formule.
--    equipements et criteres sont des listes séparées par des virgules.
--    CREATE OR REPLACE VIEW : sans risque pour les données.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_recherche_hotel AS
SELECT h.id_hotel,
       h.code_externe       AS code_hotel,
       h.nom                AS hotel,
       r.nom                AS region,
       d.nom                AS destination,
       th.libelle           AS type_hotel,
       c.libelle            AS categorie,
       c.etoiles,
       ch.id_chambre_hotel,
       ch.code_externe      AS code_chambre,
       ch.nom_commercial    AS chambre,
       tc.libelle           AS type_chambre,
       ch.capacite,
       sa.id_saison,
       sa.libelle           AS saison,
       sa.date_debut,
       sa.date_fin,
       t.formule,
       t.prix_nuit,
       t.devise,
       (SELECT GROUP_CONCAT(e.libelle ORDER BY e.libelle SEPARATOR ',')
          FROM hotel_equipement he
          JOIN equipement e ON e.id_equipement = he.id_equipement
         WHERE he.id_hotel = h.id_hotel)                       AS equipements,
       (SELECT GROUP_CONCAT(cs.libelle ORDER BY cs.libelle SEPARATOR ',')
          FROM chambre_critere cc
          JOIN critere_specifique cs ON cs.id_critere = cc.id_critere
         WHERE cc.id_chambre_hotel = ch.id_chambre_hotel)      AS criteres
FROM hotel h
JOIN destination     d  ON d.id_destination   = h.id_destination
JOIN region          r  ON r.id_region        = d.id_region
JOIN type_hotel      th ON th.id_type_hotel   = h.id_type_hotel
JOIN categorie_hotel c  ON c.id_categorie     = h.id_categorie
JOIN chambre_hotel   ch ON ch.id_hotel        = h.id_hotel AND NOT ch.est_archive
JOIN type_chambre    tc ON tc.id_type_chambre = ch.id_type_chambre
JOIN tarif           t  ON t.id_chambre_hotel = ch.id_chambre_hotel
JOIN saison          sa ON sa.id_saison       = t.id_saison
WHERE NOT h.est_archive;

-- ---------------------------------------------------------------------
-- 5. RECHERCHE MULTICRITÈRES
--    Les équipements et critères sont fournis comme tableaux JSON.
--    Tous les paramètres sont optionnels : NULL = critère ignoré.
--    Le parsing JSON utilise des tables temporaires et des boucles ; surveiller
--    les temps d'exécution avec la croissance des données et des filtres.
--    (Le DROP PROCEDURE ne touche que cette procédure, jamais les données.)
-- ---------------------------------------------------------------------
DROP PROCEDURE IF EXISTS fn_rechercher_hotels;
DELIMITER $$
CREATE PROCEDURE fn_rechercher_hotels(
    IN p_region        VARCHAR(100),
    IN p_destination   VARCHAR(100),
    IN p_type_hotel    VARCHAR(60),
    IN p_categorie     VARCHAR(60),
    IN p_etoiles_min   SMALLINT,
    IN p_equipements   JSON,
    IN p_criteres      JSON,
    IN p_capacite_min  SMALLINT,
    IN p_date          DATE,
    IN p_prix_max      DECIMAL(12,2)
)
BEGIN
    DECLARE v_index INT DEFAULT 0;
    DECLARE v_length INT DEFAULT 0;
    DECLARE v_libelle VARCHAR(80);

    DROP TEMPORARY TABLE IF EXISTS tmp_filtre_equipement;
    DROP TEMPORARY TABLE IF EXISTS tmp_filtre_critere;
    CREATE TEMPORARY TABLE tmp_filtre_equipement (
        libelle VARCHAR(80) PRIMARY KEY
    );
    CREATE TEMPORARY TABLE tmp_filtre_critere (
        libelle VARCHAR(80) PRIMARY KEY
    );

    IF p_equipements IS NOT NULL THEN
        SET v_index = 0;
        SET v_length = JSON_LENGTH(p_equipements);
        WHILE v_index < v_length DO
            SET v_libelle = JSON_UNQUOTE(JSON_EXTRACT(p_equipements, CONCAT('$[', v_index, ']')));
            INSERT IGNORE INTO tmp_filtre_equipement (libelle) VALUES (v_libelle);
            SET v_index = v_index + 1;
        END WHILE;
    END IF;

    IF p_criteres IS NOT NULL THEN
        SET v_index = 0;
        SET v_length = JSON_LENGTH(p_criteres);
        WHILE v_index < v_length DO
            SET v_libelle = JSON_UNQUOTE(JSON_EXTRACT(p_criteres, CONCAT('$[', v_index, ']')));
            INSERT IGNORE INTO tmp_filtre_critere (libelle) VALUES (v_libelle);
            SET v_index = v_index + 1;
        END WHILE;
    END IF;

    SELECT *
      FROM v_recherche_hotel v
     WHERE (p_region       IS NULL OR v.region       LIKE CONCAT('%', p_region, '%'))
       AND (p_destination  IS NULL OR v.destination  LIKE CONCAT('%', p_destination, '%'))
       AND (p_type_hotel   IS NULL OR v.type_hotel   LIKE CONCAT('%', p_type_hotel, '%'))
       AND (p_categorie    IS NULL OR v.categorie    LIKE CONCAT('%', p_categorie, '%'))
       AND (p_etoiles_min  IS NULL OR v.etoiles      >= p_etoiles_min)
       AND NOT EXISTS (
            SELECT 1
              FROM tmp_filtre_equipement f
             WHERE NOT EXISTS (
                    SELECT 1
                      FROM hotel_equipement he
                      JOIN equipement e ON e.id_equipement = he.id_equipement
                     WHERE he.id_hotel = v.id_hotel
                       AND e.libelle = f.libelle
             )
       )
       AND NOT EXISTS (
            SELECT 1
              FROM tmp_filtre_critere f
             WHERE NOT EXISTS (
                    SELECT 1
                      FROM chambre_critere cc
                      JOIN critere_specifique cs ON cs.id_critere = cc.id_critere
                     WHERE cc.id_chambre_hotel = v.id_chambre_hotel
                       AND cs.libelle = f.libelle
             )
       )
       AND (p_capacite_min IS NULL OR v.capacite     >= p_capacite_min)
       AND (p_date         IS NULL OR p_date BETWEEN v.date_debut AND v.date_fin)
       AND (p_prix_max     IS NULL OR v.prix_nuit    <= p_prix_max)
     ORDER BY v.region, v.destination, v.hotel, v.chambre, v.date_debut;

    DROP TEMPORARY TABLE tmp_filtre_equipement;
    DROP TEMPORARY TABLE tmp_filtre_critere;
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 6. EXEMPLES DE REQUÊTES (moteur de recherche + boutons CRUD)
-- ---------------------------------------------------------------------

-- 6.1 Par région et type : tous les lodges de la région Diana
-- CALL fn_rechercher_hotels('Diana', NULL, 'Lodge', NULL, NULL, NULL, NULL, NULL, NULL, NULL);

-- 6.2 Par catégorie et équipements : 4 étoiles et plus, avec piscine ET spa
-- CALL fn_rechercher_hotels(NULL, NULL, NULL, NULL, 4, JSON_ARRAY('Piscine','Spa'), NULL, NULL, NULL, NULL);

-- 6.3 Caractéristique spécifique + date : chambres vue panoramique le 20/12/2026
-- CALL fn_rechercher_hotels(NULL, NULL, NULL, NULL, NULL, NULL, JSON_ARRAY('Vue panoramique'), NULL, '2026-12-20', NULL);

-- 6.4 Retrouver une fiche à partir du code du système de cotation
-- SELECT * FROM v_recherche_hotel WHERE code_hotel = 'HTL-003';

-- 6.5 CRUD
-- Ajout :
-- Attribuer le prochain code HTL-xxx disponible ; le code doit être unique.
-- INSERT INTO hotel (code_externe, nom, id_destination, id_type_hotel, id_categorie)
-- VALUES ('HTL-009', 'Nouvel Hôtel', 1, 1, 2);
-- Modification :
-- UPDATE hotel SET telephone = '+261 20 22 111 11' WHERE id_hotel = 1;
-- Archivage (suppression logique) :
-- UPDATE hotel SET est_archive = TRUE, date_archivage = NOW() WHERE id_hotel = 2;
-- Restauration :
-- UPDATE hotel SET est_archive = FALSE, date_archivage = NULL WHERE id_hotel = 2;
-- Suppression définitive (cascade sur chambres, tarifs, équipements) :
-- DELETE FROM hotel WHERE id_hotel = 2;
