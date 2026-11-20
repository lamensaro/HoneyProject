'use strict';

const express = require('express');
const path = require('node:path');
const { ValidationError, parseVehicleFilters } = require('../api.validation');

function getRows(callResult) {
  const resultSets = callResult[0];
  if (!Array.isArray(resultSets)) return [];
  const firstResultSet = resultSets[0];
  return Array.isArray(firstResultSet) ? firstResultSet : [];
}

function createApp({ pool, logger = console }) {
  if (!pool) {
    throw new TypeError('Le pool MySQL véhicules est requis.');
  }

  const app = express();
  app.disable('x-powered-by');
  app.use(express.static(path.join(__dirname, 'public')));

  app.get('/health', async (req, res, next) => {
    try {
      await pool.query('SELECT 1');
      res.json({ status: 'ok', database: 'vehicles' });
    } catch (error) {
      next(error);
    }
  });

  app.get('/api/vehicles/filters', async (req, res, next) => {
    try {
      const queries = [
        ['brands', `SELECT DISTINCT m.nom AS value
          FROM marque m
          JOIN vehicule v ON v.id_marque = m.id_marque
          WHERE NOT v.est_archive ORDER BY value`],
        ['vehicleTypes', `SELECT DISTINCT tv.libelle AS value
          FROM type_vehicule tv
          JOIN vehicule v ON v.id_type_vehicule = tv.id_type_vehicule
          WHERE NOT v.est_archive ORDER BY value`],
        ['renters', `SELECT DISTINCT l.nom AS value
          FROM loueur l
          JOIN vehicule v ON v.id_loueur = l.id_loueur
          WHERE NOT l.est_archive AND NOT v.est_archive ORDER BY value`],
        ['fuelTypes', `SELECT DISTINCT v.carburant AS value
          FROM vehicule v WHERE NOT v.est_archive ORDER BY value`],
        ['transmissions', `SELECT DISTINCT v.transmission AS value
          FROM vehicule v WHERE NOT v.est_archive ORDER BY value`]
      ];
      const filters = {};
      await Promise.all(queries.map(async ([key, sql]) => {
        const [rows] = await pool.query(sql);
        filters[key] = rows.map(row => row.value);
      }));
      res.json(filters);
    } catch (error) {
      next(error);
    }
  });

  app.get('/api/vehicles/search', async (req, res, next) => {
    try {
      const [results] = await pool.query(
        'CALL fn_rechercher_vehicules(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        parseVehicleFilters(req.query)
      );
      const rows = getRows([results]);
      res.json({ data: rows, count: rows.length });
    } catch (error) {
      next(error);
    }
  });

  app.use((error, req, res, next) => {
    if (res.headersSent) return next(error);
    if (error instanceof ValidationError) {
      return res.status(error.statusCode).json({ error: error.message });
    }
    logger.error('Erreur API véhicules :', error);
    return res.status(500).json({ error: 'Une erreur interne est survenue.' });
  });

  return app;
}

module.exports = { createApp };
