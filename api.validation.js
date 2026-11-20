'use strict';

class ValidationError extends Error {
  constructor(message) {
    super(message);
    this.name = 'ValidationError';
    this.statusCode = 400;
  }
}

function getText(query, key, maxLength) {
  const value = query[key];
  if (value === undefined || value === '') return null;
  if (typeof value !== 'string') {
    throw new ValidationError(`Le paramètre "${key}" doit être fourni une seule fois.`);
  }

  const trimmed = value.trim();
  if (!trimmed) return null;
  if (trimmed.length > maxLength) {
    throw new ValidationError(`Le paramètre "${key}" dépasse ${maxLength} caractères.`);
  }
  return trimmed;
}

function getNumber(query, key, { integer = false, min = 0, max = Number.MAX_SAFE_INTEGER } = {}) {
  const value = getText(query, key, 32);
  if (value === null) return null;
  const number = Number(value);
  if (!Number.isFinite(number) || (integer && !Number.isInteger(number)) || number < min || number > max) {
    throw new ValidationError(`Le paramètre "${key}" doit être un nombre valide entre ${min} et ${max}.`);
  }
  return number;
}

function getBoolean(query, key) {
  const value = getText(query, key, 5);
  if (value === null) return null;
  if (value.toLowerCase() === 'true') return true;
  if (value.toLowerCase() === 'false') return false;
  throw new ValidationError(`Le paramètre "${key}" doit valoir "true" ou "false".`);
}

function getDate(query, key) {
  const value = getText(query, key, 10);
  if (value === null) return null;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    throw new ValidationError(`Le paramètre "${key}" doit respecter le format YYYY-MM-DD.`);
  }
  const date = new Date(`${value}T00:00:00.000Z`);
  if (Number(value.slice(0, 4)) < 1000 || Number.isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== value) {
    throw new ValidationError(`Le paramètre "${key}" n'est pas une date valide.`);
  }
  return value;
}

function getJsonList(query, key) {
  const value = getText(query, key, 2000);
  if (value === null) return null;
  let list;
  try {
    list = JSON.parse(value);
  } catch {
    throw new ValidationError(`Le paramètre "${key}" doit être un tableau JSON de libellés.`);
  }
  if (!Array.isArray(list) || list.length > 20 ||
      list.some(item => typeof item !== 'string' || !item.trim() || item.trim().length > 80)) {
    throw new ValidationError(`Le paramètre "${key}" doit contenir au maximum 20 libellés non vides de 80 caractères.`);
  }
  return [...new Set(list.map(item => item.trim()))];
}

function getEnum(query, key, allowed) {
  const value = getText(query, key, 20);
  if (value === null) return null;
  const normalized = value.toUpperCase();
  if (!allowed.includes(normalized)) {
    throw new ValidationError(`Valeur invalide pour "${key}". Valeurs acceptées : ${allowed.join(', ')}.`);
  }
  return normalized;
}

function parseHotelFilters(query) {
  return [
    getText(query, 'region', 100),
    getText(query, 'destination', 100),
    getText(query, 'typeHotel', 60),
    getText(query, 'categorie', 60),
    getNumber(query, 'etoilesMin', { integer: true, min: 1, max: 5 }),
    getJsonList(query, 'equipements'),
    getJsonList(query, 'criteres'),
    getNumber(query, 'capaciteMin', { integer: true, min: 1, max: 32767 }),
    getDate(query, 'date'),
    getNumber(query, 'prixMax', { min: 0, max: 9999999999.99 })
  ].map((value, index) => index === 5 || index === 6 ? (value === null ? null : JSON.stringify(value)) : value);
}

function parseVehicleFilters(query) {
  const dateDebut = getDate(query, 'dateDebut');
  const dateFin = getDate(query, 'dateFin');
  if (dateDebut && dateFin && dateFin < dateDebut) {
    throw new ValidationError('La dateFin doit être égale ou postérieure à dateDebut.');
  }

  return [
    getText(query, 'marque', 60),
    getText(query, 'typeVehicule', 60),
    getNumber(query, 'placesMin', { integer: true, min: 1, max: 32767 }),
    getNumber(query, 'consoMax', { min: 0, max: 999.9 }),
    getEnum(query, 'carburant', ['DIESEL', 'ESSENCE', 'HYBRIDE', 'ELECTRIQUE']),
    getEnum(query, 'transmission', ['MANUELLE', 'AUTOMATIQUE']),
    getBoolean(query, 'quatreXQuatre'),
    getBoolean(query, 'avecChauffeur'),
    getText(query, 'loueur', 150),
    dateDebut,
    dateFin,
    getNumber(query, 'prixMax', { min: 0, max: 9999999999.99 })
  ];
}

module.exports = {
  ValidationError,
  parseHotelFilters,
  parseVehicleFilters
};
