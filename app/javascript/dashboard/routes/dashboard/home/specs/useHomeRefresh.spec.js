import {
  REFRESH_EVERY,
  REFRESH_JITTER,
  useHomeRefresh,
} from '../useHomeRefresh';

const setHidden = hidden => {
  Object.defineProperty(document, 'hidden', {
    configurable: true,
    get: () => hidden,
  });
  document.dispatchEvent(new Event('visibilitychange'));
};

describe('useHomeRefresh', () => {
  let homeRefresh;

  beforeEach(() => {
    vi.useFakeTimers();
    setHidden(false);
  });

  afterEach(() => {
    homeRefresh?.stop();
    vi.useRealTimers();
  });

  it('refreshes once per interval while the tab is visible', () => {
    const refresh = vi.fn();
    homeRefresh = useHomeRefresh(refresh);
    homeRefresh.start();

    vi.advanceTimersByTime(REFRESH_EVERY - 1);
    expect(refresh).not.toHaveBeenCalled();

    vi.advanceTimersByTime(REFRESH_JITTER + 1);
    expect(refresh).toHaveBeenCalledTimes(1);
  });

  it('pauses while the tab is hidden', () => {
    const refresh = vi.fn();
    homeRefresh = useHomeRefresh(refresh);
    homeRefresh.start();

    setHidden(true);
    vi.advanceTimersByTime(3 * (REFRESH_EVERY + REFRESH_JITTER));

    expect(refresh).not.toHaveBeenCalled();
  });

  it('refreshes on coming back when the interval already passed', () => {
    const refresh = vi.fn();
    homeRefresh = useHomeRefresh(refresh);
    homeRefresh.start();

    setHidden(true);
    vi.advanceTimersByTime(REFRESH_EVERY + 1);
    setHidden(false);

    expect(refresh).toHaveBeenCalledTimes(1);
  });

  it('does not refresh on coming back before the interval', () => {
    const refresh = vi.fn();
    homeRefresh = useHomeRefresh(refresh);
    homeRefresh.start();

    setHidden(true);
    vi.advanceTimersByTime(1000);
    setHidden(false);

    expect(refresh).not.toHaveBeenCalled();
  });
});
