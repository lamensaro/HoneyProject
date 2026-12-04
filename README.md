# Compte rendu — intégration de la cotation

## Modifications

- Les endpoints `GET /api/hotels/search` et `GET /api/vehicles/search`
  transmettent au module de cotation les références et tarifs issus des
  procédures SQL.
- Les résultats hôtels incluent les codes hôtel/chambre, le tarif par nuit,
  la devise et la saison. Les résultats véhicules incluent le code véhicule,
  le tarif journalier, la devise, la période et le kilométrage inclus.
- Les API fournissent les tarifs unitaires ; le calcul du montant total reste
  défini par les règles du module de cotation.
- Les tests couvrent les valeurs limites valides, les dates invalides, les
  plages inversées et les paramètres hors limites.

## Vérification

- `npm test` : 13 tests réussis.
- `npm run test:integration` : 3 tests réussis avec les bases MySQL initialisées.
