'use strict';

if (window.location.protocol === 'file:') {
  window.location.replace('http://localhost:3002/');
} else {
const form = document.querySelector('#search-form');
const resultsGrid = document.querySelector('#results-grid');
const message = document.querySelector('#message');
const count = document.querySelector('#result-count');
const resultsTitle = document.querySelector('#results-title');
const defaultResultsTitle = 'Prêts à prendre la route';

function setHealth(ok) {
  document.querySelector('#health-dot').className = `status-dot ${ok ? 'ok' : 'error'}`;
  document.querySelector('#health-text').textContent = ok ? 'Base véhicules connectée' : 'Base véhicules indisponible';
}

function appendText(parent, tag, className, text) {
  const element = document.createElement(tag);
  if (className) element.className = className;
  element.textContent = text;
  parent.append(element);
  return element;
}

function addMeta(parent, label, value) {
  const item = document.createElement('div');
  appendText(item, 'span', 'meta-label', label);
  appendText(item, 'span', 'meta-value', value);
  parent.append(item);
}

function formatDate(value) {
  if (!value) return '—';
  const date = new Date(`${String(value).slice(0, 10)}T12:00:00Z`);
  return new Intl.DateTimeFormat('fr-FR', { dateStyle: 'medium', timeZone: 'UTC' }).format(date);
}

function fillSelect(name, values, placeholder) {
  const select = form.elements.namedItem(name);
  for (const value of values) {
    const option = document.createElement('option');
    option.value = value;
    option.textContent = value.charAt(0) + value.slice(1).toLowerCase();
    select.append(option);
  }
  if (placeholder) select.options[0].textContent = placeholder;
}

async function loadFilters() {
  const response = await fetch('/api/vehicles/filters');
  const filters = await response.json();
  if (!response.ok) throw new Error(filters.error || 'Impossible de charger les filtres véhicules.');
  fillSelect('marque', filters.brands, 'Toutes les marques');
  fillSelect('typeVehicule', filters.vehicleTypes, 'Tous les types');
  fillSelect('loueur', filters.renters, 'Tous les loueurs');
  fillSelect('carburant', filters.fuelTypes, 'Tous');
  fillSelect('transmission', filters.transmissions, 'Toutes');
}

function vehicleCard(vehicle) {
  const card = document.createElement('article');
  card.className = 'card';
  const top = document.createElement('div');
  top.className = 'card-top';
  appendText(top, 'h3', '', [vehicle.marque, vehicle.modele].filter(Boolean).join(' ') || 'Véhicule');
  if (vehicle.type_vehicule) appendText(top, 'span', 'badge', vehicle.type_vehicule.toUpperCase());
  card.append(top);

  appendText(card, 'p', 'location', [vehicle.loueur, vehicle.ville_loueur].filter(Boolean).join(' · ') || 'Location Honey');
  const meta = document.createElement('div');
  meta.className = 'card-meta';
  addMeta(meta, 'PLACES', vehicle.nb_places ? `${vehicle.nb_places} voyageurs` : '—');
  addMeta(meta, 'TRANSMISSION', vehicle.transmission || '—');
  addMeta(meta, 'CARBURANT', vehicle.carburant || '—');
  addMeta(meta, 'ANNÉE', vehicle.annee || '—');
  addMeta(meta, 'PÉRIODE TARIFAIRE', vehicle.periode || '—');
  card.append(meta);

  const bottom = document.createElement('div');
  bottom.className = 'card-bottom';
  const details = [vehicle.quatre_x_quatre ? '4×4' : '', vehicle.avec_chauffeur ? 'Chauffeur disponible' : '', vehicle.climatisation ? 'Climatisation' : ''].filter(Boolean).join(' · ');
  const periodDates = vehicle.date_debut && vehicle.date_fin
    ? `${formatDate(vehicle.date_debut)} – ${formatDate(vehicle.date_fin)}`
    : '';
  const distance = vehicle.km_inclus === null || vehicle.km_inclus === undefined
    ? 'Kilométrage illimité'
    : `${vehicle.km_inclus} km inclus`;
  appendText(bottom, 'p', 'features', [details, periodDates, distance].filter(Boolean).join(' · ') || 'Détails selon disponibilité');
  const price = document.createElement('span');
  price.className = 'price';
  if (vehicle.prix_jour !== null && vehicle.prix_jour !== undefined) {
    price.textContent = `${vehicle.prix_jour} ${vehicle.devise || ''}`;
    const unit = document.createElement('small');
    unit.textContent = ' / jour';
    price.append(unit);
  } else price.textContent = 'Tarif sur demande';
  bottom.append(price);
  card.append(bottom);
  return card;
}

async function checkHealth() {
  try {
    const response = await fetch('/health');
    setHealth(response.ok);
  } catch {
    setHealth(false);
  }
}

async function searchVehicles(params, showAll = false) {
  resultsGrid.replaceChildren();
  count.textContent = '';
  message.className = 'message';
  message.textContent = 'Recherche en cours…';
  resultsTitle.textContent = showAll ? 'Tous les véhicules présents dans la base' : defaultResultsTitle;
  try {
    const response = await fetch(`/api/vehicles/search?${params}`);
    const payload = await response.json();
    if (!response.ok) throw new Error(payload.error || 'La recherche a échoué.');
    count.textContent = `${payload.count} résultat${payload.count > 1 ? 's' : ''}`;
    if (!payload.data.length) {
      message.textContent = showAll
        ? 'Aucun véhicule actif n’est présent dans la base.'
        : 'Aucun véhicule ne correspond à ces critères. Essayez de les élargir.';
      return;
    }
    message.textContent = '';
    const fragment = document.createDocumentFragment();
    payload.data.forEach(vehicle => fragment.append(vehicleCard(vehicle)));
    resultsGrid.append(fragment);
  } catch (error) {
    message.classList.add('error');
    message.textContent = error.message || 'Impossible de contacter le serveur.';
  }
}

form.addEventListener('submit', event => {
  event.preventDefault();
  history.replaceState(null, '', '/');
  const params = new URLSearchParams();
  for (const [key, rawValue] of new FormData(form)) {
    const value = String(rawValue).trim();
    if (value) params.set(key, value);
  }
  searchVehicles(params);
});

form.addEventListener('reset', () => {
  resultsGrid.replaceChildren();
  count.textContent = '';
  message.className = 'message';
  message.textContent = 'Choisissez vos critères puis lancez une recherche.';
  resultsTitle.textContent = defaultResultsTitle;
});

checkHealth();
loadFilters().catch(error => {
  message.classList.add('error');
  message.textContent = error.message || 'Impossible de charger les filtres.';
});
if (new URLSearchParams(window.location.search).get('catalogue') === '1') {
  searchVehicles(new URLSearchParams(), true);
}
}
