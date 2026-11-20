'use strict';

const path = require('node:path');
require('dotenv').config({ path: path.join(__dirname, '.env') });
const mysql = require('mysql2/promise');
const { createApp } = require('./api');

const port = Number(process.env.PORT || 3002);
const required = ['MYSQL_HOST', 'MYSQL_USER', 'MYSQL_DATABASE'];
const missing = required.filter(name => !process.env[name]);
if (missing.length) {
  throw new Error(`Variables d'environnement manquantes : ${missing.join(', ')}`);
}
if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error('PORT doit être un nombre entier entre 1 et 65535.');
}

const pool = mysql.createPool({
  host: process.env.MYSQL_HOST,
  port: Number(process.env.MYSQL_PORT || 3306),
  user: process.env.MYSQL_USER,
  password: process.env.MYSQL_PASSWORD || '',
  database: process.env.MYSQL_DATABASE,
  waitForConnections: true,
  connectionLimit: 10,
  charset: 'utf8mb4'
});

const server = createApp({ pool }).listen(port, () => {
  console.log(`API véhicules disponible sur http://localhost:${port}`);
});

async function shutdown() {
  server.close(async () => {
    try {
      await pool.end();
      process.exit(0);
    } catch (error) {
      console.error('Erreur lors de la fermeture de la connexion MySQL véhicules :', error);
      process.exit(1);
    }
  });
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
