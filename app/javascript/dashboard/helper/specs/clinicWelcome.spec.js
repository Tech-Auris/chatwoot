import {
  WELCOME_SEEN_KEY,
  dismissWelcome,
  isWelcomeDismissed,
  shouldShowWelcome,
  welcomeSlides,
} from '../clinicWelcome';

describe('clinicWelcome', () => {
  beforeEach(() => sessionStorage.clear());

  describe('shouldShowWelcome', () => {
    const base = { isAvailable: true, uiSettings: {}, dismissed: false };

    it('shows on the first access of an administrator or manager of a migrated account', () => {
      expect(shouldShowWelcome(base)).toBe(true);
    });

    it('does not show outside migrated accounts or for agents', () => {
      expect(shouldShowWelcome({ ...base, isAvailable: false })).toBe(false);
    });

    it('does not show once the user has seen it', () => {
      expect(
        shouldShowWelcome({
          ...base,
          uiSettings: { [WELCOME_SEEN_KEY]: '2026-12-17T10:00:00Z' },
        })
      ).toBe(false);
    });

    it('does not show again in the session after it was closed', () => {
      expect(shouldShowWelcome({ ...base, dismissed: true })).toBe(false);
    });
  });

  describe('welcomeSlides', () => {
    it('adds the guided setup slide only while the readiness is below 100', () => {
      expect(welcomeSlides(72)).toHaveLength(7);
      expect(welcomeSlides(72).at(-1)).toBe('GUIDED');
      expect(welcomeSlides(100)).toHaveLength(6);
    });

    it('keeps 6 slides while the readiness is still loading', () => {
      expect(welcomeSlides(undefined)).toHaveLength(6);
    });
  });

  it('remembers the dismissal in the session', () => {
    expect(isWelcomeDismissed()).toBe(false);
    dismissWelcome();
    expect(isWelcomeDismissed()).toBe(true);
  });
});
