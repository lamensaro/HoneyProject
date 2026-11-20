'use strict';

const express = require('express');
const path = require('node:path');
const { ValidationError, parseHotelFilters } = require('../api.validation');

function getRows(callResult) {
  const resultSets = callResult[0];
  if (!Array.isArray(resultSets)) return [];
  const firstResultSet = resultSets[0];
  return Array.isArray(firstResultSet) ? firstResultSet : [];
}

function createApp({ pool, logger = console }) {
  if (!pool) {
    throw new TypeError('Le pool MySQL hôtels est requis.');
  }

  const app = express();
  app.disable('x-powered-by');
  app.use(express.static(path.join(__dirname, 'public')));

  app.get('/health', async (req, res, next) => {
    try {
      await pool.query('SELECT 1');
      res.json({ status: 'ok', database: 'hotel' });
    } catch (error) {
      next(error);
    }
  });

  app.get('/api/hotels/filters', async (req, res, next) => {
    try {
      const queries = [
        ['regions', `SELECT DISTINCT r.nom AS value
          FROM region r
          JOIN destination d ON d.id_region = r.id_region
          JOIN hotel h ON h.id_destination = d.id_destination
          WHERE NOT h.est_archive ORDER BY value`],
        ['destinations', `SELECT DISTINCT d.nom AS value
          FROM destination d
          JOIN hotel h ON h.id_destination = d.id_destination
          WHERE NOT h.est_archive ORDER BY value`],
        ['hotelTypes', `SELECT DISTINCT th.libelle AS value
          FROM type_hotel th
          JOIN hotel h ON h.id_type_hotel = th.id_type_hotel
          WHERE NOT h.est_archive ORDER BY value`],
        ['categories', `SELECT DISTINCT c.libelle AS value
          FROM categorie_hotel c
          JOIN hotel h ON h.id_categorie = c.id_categorie
          WHERE NOT h.est_archive ORDER BY value`],
        ['stars', `SELECT DISTINCT c.etoiles AS value
          FROM categorie_hotel c
          JOIN hotel h ON h.id_categorie = c.id_categorie
          WHERE NOT h.est_archive ORDER BY value`],
        ['equipment', `SELECT DISTINCT e.libelle AS value
          FROM equipement e
          JOIN hotel_equipement he ON he.id_equipement = e.id_equipement
          JOIN hotel h ON h.id_hotel = he.id_hotel
          WHERE NOT h.est_archive ORDER BY value`],
        ['criteria', `SELECT DISTINCT cs.libelle AS value
          FROM critere_specifique cs
          JOIN chambre_critere cc ON cc.id_critere = cs.id_critere
          JOIN chambre_hotel ch ON ch.id_chambre_hotel = cc.id_chambre_hotel
          JOIN hotel h ON h.id_hotel = ch.id_hotel
          WHERE NOT h.est_archive AND NOT ch.est_archive ORDER BY value`]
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

  app.get('/api/hotels/search', async (req, res, next) => {
    try {
      const [results] = await pool.query(
        'CALL fn_rechercher_hotels(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        parseHotelFilters(req.query)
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
    logger.error('Erreur API hôtels :', error);
    return res.status(500).json({ error: 'Une erreur interne est survenue.' });
  });

  return app;
}

module.exports = { createApp };
