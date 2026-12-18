import { mount } from '@vue/test-utils';
import { createI18n } from 'vue-i18n';
import { nextTick, reactive, ref } from 'vue';
import ScreenTour from '../ScreenTour.vue';
import { useScreenTour } from 'dashboard/composables/useScreenTour';

const route = reactive({ name: 'clinic_overview_index' });
vi.mock('vue-router', async importOriginal => ({
  ...(await importOriginal()),
  useRoute: () => route,
}));
vi.mock('dashboard/composables/useClinicWelcome', () => ({
  useClinicWelcome: () => ({ isVisible: ref(false) }),
}));

const addTarget = target => {
  const element = document.createElement('div');
  element.dataset.tour = target;
  element.scrollIntoView = vi.fn();
  document.body.appendChild(element);
  return element;
};

describe('ScreenTour', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    document.body.innerHTML = '';
    localStorage.clear();
  });
  afterEach(() => vi.useRealTimers());

  const mountTour = () =>
    mount(ScreenTour, {
      attachTo: document.body,
      global: {
        plugins: [
          createI18n({ legacy: false, locale: 'en', missingWarn: false }),
        ],
      },
    });

  it('opens by itself on the first visit, rings the step element and closes on Esc', async () => {
    const bar = addTarget('prontidao-barra');
    addTarget('botao-ajuda');
    const wrapper = mountTour();

    vi.advanceTimersByTime(700);
    await nextTick();
    await nextTick();

    expect(wrapper.text()).toContain('CLINIC_TOUR.OVERVIEW.READINESS.TITLE');
    expect(wrapper.text()).toContain('CLINIC_TOUR.PROGRESS');
    expect(bar.classList).toContain('ring-n-brand');

    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));
    await nextTick();

    expect(useScreenTour().isOpen.value).toBe(false);
    expect(bar.classList).not.toContain('ring-n-brand');
    expect(localStorage.getItem('auris:tour:clinic_overview_index')).toBe('2');
    wrapper.unmount();
  });

  it('does not open by itself once seen', async () => {
    localStorage.setItem('auris:tour:clinic_overview_index', '2');
    addTarget('prontidao-barra');
    const wrapper = mountTour();

    vi.advanceTimersByTime(5000);
    await nextTick();

    expect(useScreenTour().isOpen.value).toBe(false);
    wrapper.unmount();
  });
});
