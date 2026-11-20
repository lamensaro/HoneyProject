'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const dotenv = require('dotenv');
const mysql = require('mysql2/promise');
const { createApp: createHotelApp } = require('./hotel-api/api');
const { createApp: createVehicleApp } = require('./vehicles-api/api');

async function getApiResponse(app, pathname) {
  const server = app.listen(0);
  await new Promise(resolve => server.once('listening', resolve));
  const address = server.address();
  try {
    return await fetch(`http://127.0.0.1:${address.port}${pathname}`);
  } finally {
    await new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));
  }
}

function createPool(directory, database) {
  const file = path.join(__dirname, directory, '.env');
  const config = dotenv.parse(fs.readFileSync(file));
  assert.equal(config.MYSQL_DATABASE, database, `${file} doit cibler ${database}`);
  return mysql.createPool({
    host: config.MYSQL_HOST,
    port: Number(config.MYSQL_PORT || 3306),
    user: config.MYSQL_USER,
    password: config.MYSQL_PASSWORD || '',
    database: config.MYSQL_DATABASE,
    connectionLimit: 2,
    charset: 'utf8mb4'
  });
}

test('vehicle search excludes overlapping unavailable dates and applies combined filters', async () => {
  const pool = createPool('vehicles-api', 'honey_vehicules');
  try {
    const [overlapResult] = await pool.query(
      'CALL fn_rechercher_vehicules(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [null, null, null, null, null, null, null, null, null, '2026-11-15', '2026-11-16', null]
    );
    const overlapRows = overlapResult[0];
    assert.ok(Array.isArray(overlapRows));
    assert.equal(overlapRows.some(row => row.code_vehicule === 'VEH-001'), false);

    const [afterUnavailableResult] = await pool.query(
      'CALL fn_rechercher_vehicules(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [null, null, null, null, null, null, null, null, null, '2026-11-21', '2026-11-21', null]
    );
    assert.ok(afterUnavailableResult[0].some(row => row.code_vehicule === 'VEH-001'));

    const [combinedResult] = await pool.query(
      'CALL fn_rechercher_vehicules(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      ['Toyota', '4x4', 5, 13, 'DIESEL', null, true, true, null, '2026-11-21', '2026-11-22', 200]
    );
    const combinedRows = combinedResult[0];
    assert.ok(combinedRows.length > 0);
    assert.ok(combinedRows.every(row =>
      row.marque === 'Toyota' &&
      row.type_vehicule === '4x4' &&
      row.nb_places >= 5 &&
      row.carburant === 'DIESEL' &&
      row.quatre_x_quatre === 1 &&
      row.prix_jour <= 200
    ));
  } finally {
    await pool.end();
  }
});

test('hotel search combines destination, amenities, room criteria, date, and seasonal price', async () => {
  const pool = createPool('hotel-api', 'honey_hotel');
  try {
    const [result] = await pool.query(
      'CALL fn_rechercher_hotels(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      ['Diana', 'Nosy Be', 'Resort', 'Luxe', 5, '["Piscine","Spa"]', '["Vue mer"]', 2, '2026-12-20', 300]
    );
    const rows = result[0];
    assert.ok(rows.length > 0);
    assert.ok(rows.every(row =>
      row.region === 'Diana' &&
      row.destination === 'Nosy Be' &&
      row.type_hotel === 'Resort' &&
      row.etoiles >= 5 &&
      row.capacite >= 2 &&
      row.saison === "Fêtes de fin d'année" &&
      row.prix_nuit <= 300 &&
      row.equipements.includes('Piscine') &&
      row.equipements.includes('Spa') &&
      row.criteres.includes('Vue mer')
    ));
  } finally {
    await pool.end();
  }
});

test('filter endpoints return options from both initialized databases', async () => {
  const hotelPool = createPool('hotel-api', 'honey_hotel');
  const vehiclePool = createPool('vehicles-api', 'honey_vehicules');
  try {
    const [hotelResponse, vehicleResponse] = await Promise.all([
      getApiResponse(createHotelApp({ pool: hotelPool }), '/api/hotels/filters'),
      getApiResponse(createVehicleApp({ pool: vehiclePool }), '/api/vehicles/filters')
    ]);
    assert.equal(hotelResponse.status, 200);
    assert.equal(vehicleResponse.status, 200);
    const [hotelFilters, vehicleFilters] = await Promise.all([
      hotelResponse.json(),
      vehicleResponse.json()
    ]);
    assert.ok(hotelFilters.regions.includes('Diana'));
    assert.ok(hotelFilters.equipment.includes('Piscine'));
    assert.ok(hotelFilters.criteria.includes('Vue mer'));
    assert.ok(vehicleFilters.brands.includes('Toyota'));
    assert.ok(vehicleFilters.vehicleTypes.includes('4x4'));
    assert.ok(vehicleFilters.renters.includes('Mada 4x4 Location'));
  } finally {
    await Promise.all([hotelPool.end(), vehiclePool.end()]);
  }
});
