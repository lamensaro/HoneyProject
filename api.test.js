'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createApp: createHotelApp } = require('./hotel-api/api');
const { createApp: createVehicleApp } = require('./vehicles-api/api');

async function withServer(app, run) {
  const server = app.listen(0);
  await new Promise(resolve => server.once('listening', resolve));
  const address = server.address();
  try {
    await run(`http://127.0.0.1:${address.port}`);
  } finally {
    await new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));
  }
}

test('hotel API combines filters and returns matching search rows', async () => {
  let received;
  const app = createHotelApp({
    pool: {
      async query(sql, params) {
        received = { sql, params };
        return [[[{ hotel: 'Hôtel test' }], {}], []];
      }
    },
    logger: { error() {} }
  });

  const params = new URLSearchParams({
    region: 'Diana',
    destination: 'Nosy Be',
    typeHotel: 'Resort',
    categorie: 'Luxe',
    etoilesMin: '5',
    equipements: JSON.stringify(['Piscine', 'Spa']),
    criteres: JSON.stringify(['Vue mer']),
    capaciteMin: '2',
    date: '2026-12-20',
    prixMax: '300'
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/api/hotels/search?${params}`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { data: [{ hotel: 'Hôtel test' }], count: 1 });
  });
  assert.match(received.sql, /CALL fn_rechercher_hotels/);
  assert.deepEqual(received.params, [
    'Diana', 'Nosy Be', 'Resort', 'Luxe', 5,
    '["Piscine","Spa"]', '["Vue mer"]', 2, '2026-12-20', 300
  ]);
});

test('hotel API returns the active catalog when no filters are supplied', async () => {
  let received;
  const rows = [{ hotel: 'Hôtel enregistré' }];
  const app = createHotelApp({
    pool: {
      async query(sql, params) {
        received = { sql, params };
        return [[rows], []];
      }
    },
    logger: { error() {} }
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/api/hotels/search`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { data: rows, count: 1 });
  });
  assert.match(received.sql, /CALL fn_rechercher_hotels/);
  assert.deepEqual(received.params, Array(10).fill(null));
});

test('hotel filter options are read from the database', async () => {
  const queries = [];
  const values = {
    regions: ['Diana'],
    destinations: ['Nosy Be'],
    hotelTypes: ['Resort'],
    categories: ['Luxe'],
    stars: [5],
    equipment: ['Piscine'],
    criteria: ['Vue mer']
  };
  const app = createHotelApp({
    pool: {
      async query(sql) {
        const key = Object.keys(values).find(name => {
          const source = {
            regions: 'FROM region',
            destinations: 'FROM destination',
            hotelTypes: 'FROM type_hotel',
            categories: 'FROM categorie_hotel',
            stars: 'FROM categorie_hotel',
            equipment: 'FROM equipement',
            criteria: 'FROM critere_specifique'
          }[name];
          return sql.includes(source) && !queries.some(query => query.key === name);
        });
        queries.push({ sql, key });
        return [values[key].map(value => ({ value })), []];
      }
    },
    logger: { error() {} }
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/api/hotels/filters`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), values);
  });
  assert.equal(queries.length, 7);
  assert.ok(queries.every(query => query.sql.includes('ORDER BY value')));
});

test('vehicle API rejects an inverted date range before querying', async () => {
  let called = false;
  const app = createVehicleApp({
    pool: { async query() { called = true; return [[[]], []]; } },
    logger: { error() {} }
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/api/vehicles/search?dateDebut=2026-12-20&dateFin=2026-12-19`);
    assert.equal(response.status, 400);
    assert.match((await response.json()).error, /postérieure/);
  });
  assert.equal(called, false);
});

test('vehicle API forwards overlap dates and combined search filters to MySQL', async () => {
  let received;
  const app = createVehicleApp({
    pool: {
      async query(sql, params) {
        received = { sql, params };
        return [[[{ code_vehicule: 'VEH-002' }], {}], []];
      }
    },
    logger: { error() {} }
  });
  const params = new URLSearchParams({
    marque: 'Toyota',
    placesMin: '5',
    carburant: 'diesel',
    transmission: 'manuelle',
    quatreXQuatre: 'true',
    avecChauffeur: 'true',
    dateDebut: '2026-11-15',
    dateFin: '2026-11-16',
    prixMax: '150'
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/api/vehicles/search?${params}`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { data: [{ code_vehicule: 'VEH-002' }], count: 1 });
  });
  assert.match(received.sql, /CALL fn_rechercher_vehicules/);
  assert.deepEqual(received.params, [
    'Toyota', null, 5, null, 'DIESEL', 'MANUELLE', true, true, null,
    '2026-11-15', '2026-11-16', 150
  ]);
});

test('vehicle API returns the active catalog when no filters are supplied', async () => {
  let received;
  const rows = [{ modele: 'Véhicule enregistré' }];
  const app = createVehicleApp({
    pool: {
      async query(sql, params) {
        received = { sql, params };
        return [[rows], []];
      }
    },
    logger: { error() {} }
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/api/vehicles/search`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { data: rows, count: 1 });
  });
  assert.match(received.sql, /CALL fn_rechercher_vehicules/);
  assert.deepEqual(received.params, Array(12).fill(null));
});

test('vehicle filter options are read from the database', async () => {
  const queries = [];
  const values = {
    brands: ['Toyota'],
    vehicleTypes: ['4x4'],
    renters: ['Mada 4x4 Location'],
    fuelTypes: ['DIESEL'],
    transmissions: ['MANUELLE']
  };
  const app = createVehicleApp({
    pool: {
      async query(sql) {
        const key = Object.keys(values).find(name => {
          const source = {
            brands: 'FROM marque',
            vehicleTypes: 'FROM type_vehicule',
            renters: 'FROM loueur',
            fuelTypes: 'FROM vehicule',
            transmissions: 'FROM vehicule'
          }[name];
          return sql.includes(source) && !queries.some(query => query.key === name);
        });
        queries.push({ sql, key });
        return [values[key].map(value => ({ value })), []];
      }
    },
    logger: { error() {} }
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/api/vehicles/filters`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), values);
  });
  assert.equal(queries.length, 5);
  assert.ok(queries.every(query => query.sql.includes('ORDER BY value')));
});

test('independent API health checks its database pool', async () => {
  let checks = 0;
  const app = createHotelApp({
    pool: { async query() { checks += 1; return [[{ 1: 1 }], []]; } },
    logger: { error() {} }
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/health`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { status: 'ok', database: 'hotel' });
  });
  assert.equal(checks, 1);
});

test('independent APIs serve their corresponding interfaces', async () => {
  const hotelApp = createHotelApp({
    pool: { async query() { return [[[]], []]; } },
    logger: { error() {} }
  });
  const vehicleApp = createVehicleApp({
    pool: { async query() { return [[[]], []]; } },
    logger: { error() {} }
  });

  await withServer(hotelApp, async baseUrl => {
    const response = await fetch(baseUrl);
    assert.equal(response.status, 200);
    assert.match(response.headers.get('content-type'), /text\/html/);
    assert.match(await response.text(), /Séjours &amp; hôtels|Séjours & hôtels/);
  });
  await withServer(vehicleApp, async baseUrl => {
    const response = await fetch(baseUrl);
    assert.equal(response.status, 200);
    assert.match(response.headers.get('content-type'), /text\/html/);
    assert.match(await response.text(), /Mobilité &amp; véhicules|Mobilité & véhicules/);
  });
});

test('hotel search exposes quotation identifiers and preserves valid lower-bound filters', async () => {
  const row = {
    code_hotel: 'HTL-001',
    code_chambre: 'CH-001',
    date_debut: '2024-02-01',
    date_fin: '2024-03-31',
    formule: 'Petit-déjeuner',
    prix_nuit: '0.00',
    devise: 'EUR'
  };
  let received;
  const app = createHotelApp({
    pool: {
      async query(sql, params) {
        received = { sql, params };
        return [[[row]], []];
      }
    },
    logger: { error() {} }
  });
  const params = new URLSearchParams({
    date: '2024-02-29',
    etoilesMin: '1',
    capaciteMin: '1',
    prixMax: '0'
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/api/hotels/search?${params}`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { data: [row], count: 1 });
  });
  assert.match(received.sql, /CALL fn_rechercher_hotels/);
  assert.deepEqual(received.params, [
    null, null, null, null, 1, null, null, 1, '2024-02-29', 0
  ]);
});

test('vehicle search exposes quotation identifiers and preserves valid zero and same-day filters', async () => {
  const row = {
    code_vehicule: 'VEH-001',
    date_debut: '2024-02-01',
    date_fin: '2024-03-31',
    prix_jour: '0.00',
    devise: 'EUR',
    km_inclus: 0
  };
  let received;
  const app = createVehicleApp({
    pool: {
      async query(sql, params) {
        received = { sql, params };
        return [[[row]], []];
      }
    },
    logger: { error() {} }
  });
  const params = new URLSearchParams({
    dateDebut: '2024-02-29',
    dateFin: '2024-02-29',
    placesMin: '1',
    consoMax: '0',
    quatreXQuatre: 'false',
    avecChauffeur: 'false',
    prixMax: '0'
  });

  await withServer(app, async baseUrl => {
    const response = await fetch(`${baseUrl}/api/vehicles/search?${params}`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { data: [row], count: 1 });
  });
  assert.match(received.sql, /CALL fn_rechercher_vehicules/);
  assert.deepEqual(received.params, [
    null, null, 1, 0, null, null, false, false, null,
    '2024-02-29', '2024-02-29', 0
  ]);
});

test('hotel search rejects invalid quotation filter boundaries before querying', async () => {
  let calls = 0;
  const app = createHotelApp({
    pool: { async query() { calls += 1; return [[[]], []]; } },
    logger: { error() {} }
  });
  const tooManyAmenities = JSON.stringify(Array.from({ length: 21 }, (_, index) => `Amenity ${index}`));
  const invalidQueries = [
    'date=2025-02-29',
    'etoilesMin=6',
    'prixMax=10000000000',
    `equipements=${encodeURIComponent(tooManyAmenities)}`,
    'date=2026-02-01&date=2026-02-02'
  ];

  await withServer(app, async baseUrl => {
    for (const query of invalidQueries) {
      const response = await fetch(`${baseUrl}/api/hotels/search?${query}`);
      assert.equal(response.status, 400, query);
    }
  });
  assert.equal(calls, 0);
});

test('vehicle search rejects invalid quotation filter boundaries before querying', async () => {
  let calls = 0;
  const app = createVehicleApp({
    pool: { async query() { calls += 1; return [[[]], []]; } },
    logger: { error() {} }
  });
  const invalidQueries = [
    'dateDebut=2025-02-29',
    'dateDebut=2026-12-20&dateFin=2026-12-19',
    'consoMax=1000',
    'carburant=GPL',
    'placesMin=5&placesMin=6'
  ];

  await withServer(app, async baseUrl => {
    for (const query of invalidQueries) {
      const response = await fetch(`${baseUrl}/api/vehicles/search?${query}`);
      assert.equal(response.status, 400, query);
    }
  });
  assert.equal(calls, 0);
});
