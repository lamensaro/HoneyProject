# API de recherche Honey

Le projet fournit deux API indépendantes pour les recherches d'hôtels et de
véhicules. Elles se trouvent dans `hotel-api/` et `vehicles-api/`, chacune avec
sa propre interface, sa configuration `.env` et sa connexion à une seule base
MySQL.

## Démarrage

1. Installer Node.js 18 ou plus récent et MySQL.
2. Créer les deux bases en exécutant `honey_hotel.sql` et
   `honey_vehicules.sql`.
3. Depuis la racine du projet, exécuter `npm install`.
4. Pour chaque API, copier le `.env.example` de son dossier en `.env`, puis
   renseigner les identifiants MySQL :
   - `hotel-api/.env` doit cibler `honey_hotel` (port API `3001`).
   - `vehicles-api/.env` doit cibler `honey_vehicules` (port API `3002`).
5. Démarrer chaque interface dans un terminal séparé avec `npm run start:hotel`
   et `npm run start:vehicles`.
6. Lancer les tests unitaires avec `npm test`. Pour tester les procédures et les
   données MySQL réelles, exécuter `npm run test:integration`.

Les deux `.env` peuvent utiliser le même serveur et le même compte MySQL si ce
compte a les droits nécessaires sur les deux bases. Le port `MYSQL_PORT`
désigne le port MySQL ; `PORT` désigne le port de l'API correspondante.
Ne pas partager ni versionner les fichiers `.env`.

Les interfaces sont servies directement par chaque API :

- Hôtels : `http://localhost:3001/`
- Véhicules : `http://localhost:3002/`
- Le lien « Voir toutes les données » affiche le catalogue actif de la base
  correspondante ; il peut aussi être ouvert directement avec
  `http://localhost:3001/?catalogue=1` ou `http://localhost:3002/?catalogue=1`.

Il faut ouvrir ces adresses dans le navigateur, et non ouvrir les fichiers
`index.html` directement depuis l'explorateur (`file://`). Si un fichier HTML
est ouvert directement alors que le serveur fonctionne, la page redirige vers
l'adresse locale correspondante.

Chaque utilisateur MySQL doit disposer des droits nécessaires sur sa base,
notamment pour exécuter la procédure de recherche et effectuer la vérification
`SELECT 1`. Utiliser des comptes dédiés avec les privilèges minimaux requis.

## API hôtels

- `GET http://localhost:3001/health` vérifie la connexion à `honey_hotel`.
- `GET http://localhost:3001/api/hotels/filters` renvoie les régions,
  destinations, types, catégories, étoiles, équipements et critères actifs
  depuis la base.
- `GET http://localhost:3001/api/hotels/search` accepte `region`,
  `destination`, `typeHotel`, `categorie`, `etoilesMin` (1-5), `equipements`
  et `criteres` (tableaux JSON), `capaciteMin`, `date` (`YYYY-MM-DD`) et
  `prixMax`. Sans paramètre, la route renvoie toutes les fiches actives du
  catalogue (hôtel, chambre et tarif).

## API véhicules

- `GET http://localhost:3002/health` vérifie la connexion à
  `honey_vehicules`.
- `GET http://localhost:3002/api/vehicles/filters` renvoie les marques, types,
  loueurs, carburants et transmissions présents dans la base.
- `GET http://localhost:3002/api/vehicles/search` accepte `marque`,
  `typeVehicule`, `placesMin`,
  `consoMax`, `carburant` (`DIESEL`, `ESSENCE`, `HYBRIDE`, `ELECTRIQUE`),
  `transmission` (`MANUELLE`, `AUTOMATIQUE`), `quatreXQuatre`,
  `avecChauffeur` (`true`/`false`), `loueur`, `dateDebut`, `dateFin` et
  `prixMax`. Sans paramètre, la route renvoie toutes les fiches actives du
  catalogue (véhicule et tarif).

Les paramètres omis sont ignorés. Les listes JSON doivent être encodées comme
valeur de paramètre URL, par exemple :

```text
/api/hotels/search?equipements=%5B%22Piscine%22%2C%22Spa%22%5D
```

Une recherche réussie renvoie `{ "data": [...], "count": n }`. Les paramètres
invalides renvoient le statut HTTP 400 ; les erreurs internes renvoient HTTP
500 sans exposer les détails de la base.

Les résultats hôtels affichent le tarif, la formule et les dates de saison.
Les résultats véhicules affichent le tarif journalier, la période tarifaire,
les dates de validité et le kilométrage inclus. Les tests d'intégration
nécessitent les deux bases initialisées avec les scripts SQL du projet.

## Données pour le module de cotation

Les endpoints de recherche sont les points d'entrée du module de cotation. Ils
transmettent dans `data` les lignes retournées par les procédures SQL, sans
calculer de total :

- Hôtels : `code_hotel`, `code_chambre`, `date_debut`, `date_fin`, `formule`,
  `prix_nuit` et `devise`. La date de recherche sélectionne une saison tarifaire.
- Véhicules : `code_vehicule`, `date_debut`, `date_fin`, `prix_jour`,
  `devise` et `km_inclus`. La date de début sélectionne une période tarifaire ;
  la plage complète est contrôlée vis-à-vis des indisponibilités.

Le module peut utiliser les codes externes pour identifier l'offre à coter et
les prix unitaires pour calculer son montant selon ses propres règles
(nombre de nuits ou de jours, quantités et éventuels frais).
