// Clinic welcome slides: who sees them and when (the Dashboard's `/bem-vindo`).
//
// Administrators and managers of accounts migrated off the Dashboard see the cover and the slides
// on their first access, and never again. "Seen" is a stamp in the user's `ui_settings`, so another
// computer doesn't repeat it. The session flag keeps a closed presentation closed while the stamp
// is still being saved (or if saving fails): sessionStorage on purpose, the stamp is what counts.

export const WELCOME_SEEN_KEY = 'clinic_welcome_seen_at';
const DISMISSED_KEY = 'auris:bem-vindo:dispensada';

// Slide keys (i18n under CLINIC_WELCOME.SLIDES.<KEY>) in order. The last one (guided setup) only
// shows while the clinic's readiness is below 100%.
export const FIXED_SLIDES = [
  'FLOW',
  'MENU',
  'READINESS',
  'DATA',
  'FIELD_HELP',
  'HELP',
];
export const GUIDED_SLIDE = 'GUIDED';

export const shouldShowWelcome = ({ isAvailable, uiSettings, dismissed }) =>
  isAvailable && !!uiSettings && !uiSettings[WELCOME_SEEN_KEY] && !dismissed;

export const hasGuidedSlide = score => typeof score === 'number' && score < 100;

export const welcomeSlides = score =>
  hasGuidedSlide(score) ? [...FIXED_SLIDES, GUIDED_SLIDE] : FIXED_SLIDES;

export const isWelcomeDismissed = () =>
  sessionStorage.getItem(DISMISSED_KEY) === '1';

export const dismissWelcome = () => sessionStorage.setItem(DISMISSED_KEY, '1');
