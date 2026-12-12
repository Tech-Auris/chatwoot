import RetrospectiveAPI from 'dashboard/api/retrospective';
import { shouldAutoOpen, useRetrospective } from '../useRetrospective';

const updateUISettings = vi.fn();
let uiSettings = {};

vi.mock('dashboard/api/retrospective', () => ({ default: { get: vi.fn() } }));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({
    uiSettings: { value: uiSettings },
    updateUISettings,
  }),
}));

const STARTS_AT = '2026-12-15T00:00:00-03:00';

describe('shouldAutoOpen', () => {
  const campaign = new Date('2026-12-20T12:00:00-03:00');
  const preview = new Date('2026-12-11T12:00:00-03:00');

  it('opens when it was never closed', () => {
    expect(shouldAutoOpen(undefined, STARTS_AT, preview)).toBe(true);
  });

  it('does not open again once closed', () => {
    expect(
      shouldAutoOpen('2026-12-16T10:00:00-03:00', STARTS_AT, campaign)
    ).toBe(false);
    expect(
      shouldAutoOpen('2026-12-10T10:00:00-03:00', STARTS_AT, preview)
    ).toBe(false);
  });

  it('opens again on 15/12 for whoever only closed the preview', () => {
    expect(
      shouldAutoOpen('2026-12-10T10:00:00-03:00', STARTS_AT, campaign)
    ).toBe(true);
  });
});

describe('useRetrospective', () => {
  beforeEach(() => {
    vi.stubGlobal(
      'FontFace',
      vi.fn(() => ({ load: vi.fn() }))
    );
    Object.defineProperty(document, 'fonts', {
      value: { add: vi.fn() },
      configurable: true,
    });
    updateUISettings.mockReset();
  });

  it('opens by itself the first time and marks it as seen when closed', async () => {
    uiSettings = {};
    RetrospectiveAPI.get.mockResolvedValue({
      data: { starts_at: '2026-01-01T00:00:00-03:00', slides: [{}] },
    });
    const { load, isOpen, isAvailable, close } = useRetrospective();

    await load(1);

    expect(RetrospectiveAPI.get).toHaveBeenCalledWith(2026);
    expect(isAvailable.value).toBe(true);
    expect(isOpen.value).toBe(true);

    close();
    expect(isOpen.value).toBe(false);
    expect(updateUISettings).toHaveBeenCalledWith({
      retrospective_2026_seen_at: expect.any(String),
    });
  });

  it('keeps it closed when already seen and hides it when there is nothing to show', async () => {
    uiSettings = { retrospective_2026_seen_at: new Date().toISOString() };
    RetrospectiveAPI.get.mockResolvedValue({
      data: { starts_at: '2026-01-01T00:00:00-03:00', slides: [{}] },
    });
    const { load, isOpen, isAvailable } = useRetrospective();

    await load(2);
    expect(isAvailable.value).toBe(true);
    expect(isOpen.value).toBe(false);

    RetrospectiveAPI.get.mockResolvedValue({ data: '' });
    await load(3);
    expect(isAvailable.value).toBe(false);
  });
});
