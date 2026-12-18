// Screen tours ("Ajuda desta tela"), by route name. Each step points at a `[data-tour]` element;
// steps whose element isn't on the screen are skipped, so the tour follows what the user sees.
// Texts live under CLINIC_TOUR.<ROUTE>.<KEY>.{TITLE,TEXT}. Raise `version` when the steps really
// change: whoever has seen the tour sees it once more.
export const SCREEN_TOURS = {
  clinic_overview_index: {
    i18nKey: 'OVERVIEW',
    version: 2,
    steps: [
      { target: 'prontidao-barra', key: 'READINESS' },
      { target: 'essencial-item', key: 'ESSENTIAL' },
      { target: 'unidade-linha', key: 'UNIT' },
      { target: 'tile-primeiro', key: 'TILES' },
      { target: 'ferramenta-chip', key: 'TOOLS' },
      { target: 'checklist-item', key: 'CHECKLIST' },
      { target: 'validar-tudo', key: 'GUIDED' },
      { target: 'ultimas-alteracoes', key: 'CHANGES' },
      { target: 'botao-ajuda', key: 'HELP_BUTTON' },
    ],
  },
};

const seenKey = routeName => `auris:tour:${routeName}`;

export const findTourTarget = target =>
  document.querySelector(`[data-tour="${target}"]`);

export const isTourSeen = routeName =>
  Number(localStorage.getItem(seenKey(routeName))) >=
  SCREEN_TOURS[routeName].version;

export const markTourSeen = routeName =>
  localStorage.setItem(
    seenKey(routeName),
    String(SCREEN_TOURS[routeName].version)
  );
