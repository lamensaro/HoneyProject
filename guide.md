# Guide d'installation et d'utilisation

Ce guide permet d'installer le projet Honey depuis GitHub et de démarrer ses
deux applications : la recherche d'hôtels et la recherche de véhicules.

## 1. Prérequis

Installer sur l'ordinateur :

- Node.js 18 ou une version plus récente (npm est inclus avec Node.js) ;
- MySQL 8 ou une version compatible avec les scripts du projet ;
- Git ;
- un navigateur Web.

## 2. Récupérer le projet

Depuis un terminal, cloner le dépôt GitHub :

```powershell
git clone https://github.com/lamensaro/HoneyProject.git
cd HoneyProject
```

Le projet contient deux API indépendantes :

- `hotel-api/` se connecte à la base `honey_hotel` et utilise le port `3001` ;
- `vehicles-api/` se connecte à la base `honey_vehicules` et utilise le port
  `3002`.

## 3. Créer et initialiser les bases MySQL

Dans MySQL Workbench ou phpMyAdmin, importer les fichiers SQL à la racine du
projet :

1. `honey_hotel.sql`
2. `honey_vehicules.sql`

Ces scripts créent les bases, les tables, les vues, les procédures de recherche
et les données de démonstration. Ils peuvent être exécutés séparément. Pour les
importer, utiliser un compte MySQL autorisé à créer les bases, tables, vues et
procédures et à insérer les données. Cela nécessite notamment les privilèges
`CREATE`, `CREATE VIEW`, `CREATE ROUTINE` et `INSERT` ; `ALTER ROUTINE` est
nécessaire pour remplacer les procédures existantes et `DROP` pour remplacer
les vues existantes lors d'une réimportation. Le privilège `CREATE` global ou
équivalent est nécessaire pour créer les bases si elles n'existent pas encore.

Les procédures de recherche s'appellent `fn_rechercher_hotels` dans
`honey_hotel` et `fn_rechercher_vehicules` dans `honey_vehicules`. Pour
l'exécution des API, le compte MySQL configuré doit avoir `SELECT` sur les
données de sa base (pour les filtres) et `EXECUTE` sur la procédure de
recherche correspondante. Un même compte peut être utilisé pour les deux APIs
s'il a ces droits sur les deux bases. Privilégier un compte dédié à l'exécution
des API, distinct du compte utilisé pour importer les scripts.

## 4. Configurer les connexions MySQL

Chaque API lit le fichier `.env` situé dans son propre dossier. Depuis la
racine du projet, créer les fichiers locaux à partir des modèles :

```powershell
Copy-Item hotel-api\.env.example hotel-api\.env
Copy-Item vehicles-api\.env.example vehicles-api\.env
```

Ouvrir chaque fichier `.env` et remplacer les valeurs d'exemple par celles de
l'installation MySQL. Exemple de contenu pour `hotel-api\.env` :

```dotenv
PORT=3001
MYSQL_HOST=127.0.0.1
MYSQL_PORT=3306
MYSQL_USER=<UTILISATEUR_MYSQL>
MYSQL_PASSWORD=<MOT_DE_PASSE_MYSQL>
MYSQL_DATABASE=honey_hotel
```

Exemple de contenu pour `vehicles-api\.env` :

```dotenv
PORT=3002
MYSQL_HOST=127.0.0.1
MYSQL_PORT=3306
MYSQL_USER=<UTILISATEUR_MYSQL>
MYSQL_PASSWORD=<MOT_DE_PASSE_MYSQL>
MYSQL_DATABASE=honey_vehicules
```

Remplacer les valeurs entre chevrons par les identifiants réels ; ne pas
conserver les chevrons. Si MySQL est installé sur un autre ordinateur, remplacer
`127.0.0.1` par son nom d'hôte ou son adresse.

Les fichiers `.env` contiennent des identifiants privés. Ils sont exclus du
dépôt GitHub par `.gitignore` et ne doivent pas être envoyés sur GitHub ni
communiqués publiquement. Les fichiers `.env.example` ne sont que des modèles :
ils ne contiennent pas de mot de passe fonctionnel.

## 5. Installer les dépendances

Le seul `package.json` du projet se trouve à la racine : les deux API utilisent
les dépendances installées par cette commande. Il n'est pas nécessaire
d'exécuter `npm install` dans `hotel-api\` ni dans `vehicles-api\`.

À la racine du projet :

```powershell
npm install
```

## 6. Démarrer les applications

Ouvrir deux terminaux à la racine du projet.

Dans le premier :

```powershell
npm run start:hotel
```

Dans le second :

```powershell
npm run start:vehicles
```

Garder les terminaux ouverts pendant l'utilisation. Les interfaces sont
disponibles ici :

- Hôtels : <http://localhost:3001/>
- Véhicules : <http://localhost:3002/>
- Catalogue complet des hôtels actifs : <http://localhost:3001/?catalogue=1>
- Catalogue complet des véhicules actifs :
  <http://localhost:3002/?catalogue=1>

Le lien « Voir toutes les données » dans chaque interface affiche les fiches
actives présentes dans la base correspondante.

Pour les recherches, le paramètre hôtel `date` est une date unique au format
`YYYY-MM-DD` ; il filtre les tarifs dont la saison inclut ce jour. Les dates de
saison affichées dans les résultats représentent la période de validité du
tarif, pas une plage de dates à fournir pour la recherche. Pour les véhicules,
`dateDebut` et `dateFin` définissent une plage au format `YYYY-MM-DD` ; si une
seule des deux est fournie, elle est utilisée comme date de début et de fin.
Les paramètres `quatreXQuatre` et `avecChauffeur` des véhicules acceptent
`true` ou `false` (booléens transmis comme texte dans l'URL).

## 7. Vérifier le fonctionnement

Les adresses de santé confirment que chaque API peut joindre sa base :

- <http://localhost:3001/health>
- <http://localhost:3002/health>

Une connexion réussie renvoie un JSON avec le statut `ok`. Pour lancer les tests
unitaires, exécuter à la racine :

```powershell
npm test
```

Les tests d'intégration utilisent les deux bases MySQL et les fichiers `.env`
locaux :

```powershell
npm run test:integration
```

## 8. Dépannage

- **Variables d'environnement manquantes** : vérifier que les deux fichiers
  `.env` ont été créés dans les bons dossiers et que `MYSQL_HOST`,
  `MYSQL_USER` et `MYSQL_DATABASE` sont renseignés.
- **Connexion MySQL refusée** : vérifier que MySQL fonctionne, que
  `MYSQL_HOST` et `MYSQL_PORT` sont corrects et que le compte a accès à la base
  correspondante.
- **Base ou procédure introuvable** : importer le script SQL de cette base,
  puis redémarrer l'API.
- **Port déjà utilisé** : arrêter le programme qui occupe le port `3001` ou
  `3002`, ou modifier `PORT` dans le `.env` concerné et ouvrir l'interface sur
  ce nouveau port.
- **Page inaccessible** : vérifier que le terminal de l'API correspondante est
  toujours ouvert et qu'aucune erreur n'y est affichée.

Pour la liste des routes et des paramètres de recherche, consulter
[API.md](./API.md).
