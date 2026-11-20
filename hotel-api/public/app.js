'use strict';

if (window.location.protocol === 'file:') {
  window.location.replace('http://localhost:3001/');
} else {
const form = document.querySelector('#search-form');
const resultsGrid = document.querySelector('#results-grid');
const message = document.querySelector('#message');
const count = document.querySelector('#result-count');
const resultsTitle = document.querySelector('#results-title');
const defaultResultsTitle = 'Votre prochaine escapade';

function setHealth(ok) {
  document.querySelector('#health-dot').className = `status-dot ${ok ? 'ok' : 'error'}`;
  document.querySelector('#health-text').textContent = ok ? 'Base hôtels connectée' : 'Base hôtels indisponible';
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

function fillSelect(name, values, placeholder, format = value => value) {
  const select = form.elements.namedItem(name);
  for (const value of values) {
    const option = document.createElement('option');
    option.value = value;
    option.textContent = format(value);
    select.append(option);
  }
  if (placeholder) select.options[0].textContent = placeholder;
}

async function loadFilters() {
  const response = await fetch('/api/hotels/filters');
  const filters = await response.json();
  if (!response.ok) throw new Error(filters.error || 'Impossible de charger les filtres hôtels.');
  fillSelect('region', filters.regions, 'Toutes les régions');
  fillSelect('destination', filters.destinations, 'Toutes les destinations');
  fillSelect('typeHotel', filters.hotelTypes, 'Tous les types');
  fillSelect('categorie', filters.categories, 'Toutes les catégories');
  fillSelect('etoilesMin', filters.stars, 'Toutes', value => `${value} étoile${value > 1 ? 's' : ''}`);
  fillSelect('equipements', filters.equipment, '');
  fillSelect('criteres', filters.criteria, '');
}

function hotelCard(hotel) {
  const card = document.createElement('article');
  card.className = 'card';
  const top = document.createElement('div');
  top.className = 'card-top';
  appendText(top, 'h3', '', hotel.hotel || 'Hôtel');
  if (hotel.etoiles) appendText(top, 'span', 'badge', `${hotel.etoiles} ÉTOILES`);
  card.append(top);

  const location = [hotel.destination, hotel.region].filter(Boolean).join(' · ');
  appendText(card, 'p', 'location', location || hotel.type_hotel || 'Séjour Honey');

  const meta = document.createElement('div');
  meta.className = 'card-meta';
  addMeta(meta, 'CHAMBRE', hotel.chambre || hotel.type_chambre || '—');
  addMeta(meta, 'CAPACITÉ', hotel.capacite ? `${hotel.capacite} voyageurs` : '—');
  addMeta(meta, 'TYPE', hotel.type_hotel || '—');
  addMeta(meta, 'SAISON', hotel.saison || '—');
  const price = document.createElement('div');
  price.className = 'price-container';
  const priceLabel = document.createElement('span');
  priceLabel.className = 'meta-label';
  priceLabel.textContent = 'À PARTIR DE';
  const priceValue = document.createElement('span');
  priceValue.className = 'price';
  if (hotel.prix_nuit !== null && hotel.prix_nuit !== undefined) {
    priceValue.textContent = `${hotel.prix_nuit} ${hotel.devise || ''}`;
    const unit = document.createElement('small');
    unit.textContent = ' / nuit';
    priceValue.append(unit);
  } else priceValue.textContent = 'Tarif sur demande';
  price.append(priceLabel, priceValue);
  meta.append(price);
  card.append(meta);

  const features = [
    hotel.formule ? `Formule : ${hotel.formule}` : '',
    hotel.date_debut && hotel.date_fin ? `${formatDate(hotel.date_debut)} – ${formatDate(hotel.date_fin)}` : '',
    hotel.equipements ? `Équipements : ${hotel.equipements}` : '',
    hotel.criteres ? `Chambre : ${hotel.criteres}` : ''
  ].filter(Boolean).join(' · ');
  if (features) appendText(card, 'p', 'features', features);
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

function buildSearchParams() {
  const params = new URLSearchParams();
  for (const [key, rawValue] of new FormData(form)) {
    if (key === 'equipements' || key === 'criteres') continue;
    const value = String(rawValue).trim();
    if (value) params.set(key, value);
  }
  for (const key of ['equipements', 'criteres']) {
    const values = [...form.elements.namedItem(key).selectedOptions].map(option => option.value);
    if (values.length) params.set(key, JSON.stringify(values));
  }
  return params;
}

async function searchHotels(params, showAll = false) {
  resultsGrid.replaceChildren();
  count.textContent = '';
  message.className = 'message';
  message.textContent = 'Recherche en cours…';
  resultsTitle.textContent = showAll ? 'Tous les séjours présents dans la base' : defaultResultsTitle;
  try {
    const response = await fetch(`/api/hotels/search?${params}`);
    const payload = await response.json();
    if (!response.ok) throw new Error(payload.error || 'La recherche a échoué.');
    count.textContent = `${payload.count} résultat${payload.count > 1 ? 's' : ''}`;
    if (!payload.data.length) {
      message.textContent = showAll
        ? 'Aucun séjour actif n’est présent dans la base.'
        : 'Aucun séjour ne correspond à ces critères. Essayez de les élargir.';
      return;
    }
    message.textContent = '';
    const fragment = document.createDocumentFragment();
    payload.data.forEach(hotel => fragment.append(hotelCard(hotel)));
    resultsGrid.append(fragment);
  } catch (error) {
    message.classList.add('error');
    message.textContent = error.message || 'Impossible de contacter le serveur.';
  }
}

form.addEventListener('submit', event => {
  event.preventDefault();
  history.replaceState(null, '', '/');
  searchHotels(buildSearchParams());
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
  searchHotels(new URLSearchParams(), true);
}
}
