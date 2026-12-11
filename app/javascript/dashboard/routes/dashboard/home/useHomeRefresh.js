// The periodic refresh of the Início page. Every open page recomputes the
// cards, so it is slow and spread out (attendants who opened the page together
// do not hit the database together) and it pauses while the tab is hidden.
// Coming back to the tab refreshes right away if the interval already passed.
export const REFRESH_EVERY = 10 * 60 * 1000;
export const REFRESH_JITTER = 30 * 1000;

export function useHomeRefresh(refresh) {
  let timer;
  let lastRefreshAt = Date.now();

  const run = () => {
    lastRefreshAt = Date.now();
    refresh();
  };

  const schedule = () => {
    clearTimeout(timer);
    const remaining = Math.max(REFRESH_EVERY - (Date.now() - lastRefreshAt), 0);
    timer = setTimeout(
      () => {
        run();
        schedule();
      },
      remaining + Math.random() * REFRESH_JITTER
    );
  };

  const onVisibilityChange = () => {
    if (document.hidden) {
      clearTimeout(timer);
      return;
    }
    if (Date.now() - lastRefreshAt >= REFRESH_EVERY) run();
    schedule();
  };

  const start = () => {
    lastRefreshAt = Date.now();
    document.addEventListener('visibilitychange', onVisibilityChange);
    if (!document.hidden) schedule();
  };

  const stop = () => {
    clearTimeout(timer);
    document.removeEventListener('visibilitychange', onVisibilityChange);
  };

  return { start, stop };
}
