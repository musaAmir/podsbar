'use strict';
const modeButtons = [...document.querySelectorAll('[data-display]')];
const descriptions = { both: 'Both buds: left 88 percent, right 84 percent.', lowest: 'Lowest bud: right 84 percent.', none: 'Icon only: two battery capsules with no numbers.' };
function setDisplayMode(mode) {
  if (!Object.hasOwn(descriptions, mode)) return;
  document.querySelectorAll('.pod-reading').forEach(reading => reading.dataset.mode = mode);
  modeButtons.forEach(button => button.setAttribute('aria-pressed', String(button.dataset.display === mode)));
  document.querySelector('#display-description').textContent = descriptions[mode];
}
modeButtons.forEach(button => button.addEventListener('click', () => setDisplayMode(button.dataset.display)));
const trigger = document.querySelector('.menu-trigger');
const popover = document.querySelector('#app-popover');
function showPopover(show) {
  trigger.setAttribute('aria-expanded', String(show));
  popover.hidden = !show;
}
trigger.addEventListener('click', () => {
  const opening = popover.hidden;
  hideConnection();
  showPopover(opening);
});
popover.addEventListener('keydown', event => {
  if (event.key !== 'Escape') return;
  showPopover(false);
  trigger.focus();
});
document.querySelector('.demo-refresh').addEventListener('click', () => {
  document.querySelector('#demo-freshness').textContent = 'Example refreshed just now';
});
function openLinkedDetail() {
  if (location.hash !== '#install-note') return;
  document.querySelector('#install-note').open = true;
}
document.querySelectorAll('a[href="#install-note"]').forEach(link => link.addEventListener('click', () => {
  document.querySelector('#install-note').open = true;
}));
window.addEventListener('hashchange', openLinkedDetail);
openLinkedDetail();
const film = document.querySelector('.film-video');
if (film && 'IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  new IntersectionObserver(([entry]) => {
    if (entry.isIntersecting) film.play().catch(() => {});
    else film.pause();
  }, { threshold: 0.5 }).observe(film);
}

const heroActions = document.querySelector('.hero-actions');
function updateHeader() {
  document.body.classList.toggle('is-float', window.scrollY > 8);
  document.body.classList.toggle('is-past-cta', heroActions.getBoundingClientRect().bottom < 60);
}
window.addEventListener('scroll', updateHeader, { passive: true });
window.addEventListener('resize', updateHeader);
updateHeader();

const card = document.querySelector('.connection');
const announcement = document.querySelector('#connect-description');
let dismissal;
let restorePopover = false;
function hideConnection() {
  clearTimeout(dismissal);
  if (restorePopover) showPopover(true);
  restorePopover = false;
  card.hidden = true;
  announcement.textContent = '';
}
document.querySelector('#connect').addEventListener('click', () => {
  hideConnection();
  restorePopover = !popover.hidden;
  showPopover(false);
  card.hidden = false;
  const bounds = card.getBoundingClientRect();
  if (bounds.bottom > innerHeight || bounds.top < 64) {
    card.scrollIntoView({ block: 'center' });
  }
  announcement.textContent = 'AirPods Pro 3 connected. Left 88%, right 84%, case 100%.';
  dismissal = setTimeout(hideConnection, 4000);
});
document.addEventListener('keydown', event => {
  if (event.key === 'Escape') hideConnection();
});
