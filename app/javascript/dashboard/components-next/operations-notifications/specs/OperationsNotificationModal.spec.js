import { shallowMount } from '@vue/test-utils';
import OperationsNotificationModal from '../OperationsNotificationModal.vue';

const dispatch = vi.fn(() => Promise.resolve());

vi.mock('vuex', () => ({
  useStore: () => ({
    dispatch,
    getters: {
      'operationsNotifications/getPending': [],
      'operationsNotifications/getUIFlags': {},
    },
  }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const FIVE_MINUTES = 5 * 60 * 1000;
const fetchCalls = () =>
  dispatch.mock.calls.filter(
    ([action]) => action === 'operationsNotifications/fetchPending'
  ).length;
const setHidden = hidden => {
  Object.defineProperty(document, 'hidden', {
    configurable: true,
    get: () => hidden,
  });
  document.dispatchEvent(new Event('visibilitychange'));
};

describe('OperationsNotificationModal polling', () => {
  let wrapper;

  beforeEach(() => {
    vi.useFakeTimers();
    dispatch.mockClear();
    setHidden(false);
    wrapper = shallowMount(OperationsNotificationModal);
    dispatch.mockClear();
  });

  afterEach(() => {
    wrapper.unmount();
    vi.useRealTimers();
  });

  it('polls pending notifications every 5 minutes', () => {
    vi.advanceTimersByTime(FIVE_MINUTES - 1);
    expect(fetchCalls()).toBe(0);
    vi.advanceTimersByTime(1);
    expect(fetchCalls()).toBe(1);
  });

  it('stops polling while the tab is hidden and fetches when it comes back', () => {
    setHidden(true);
    vi.advanceTimersByTime(FIVE_MINUTES * 3);
    expect(fetchCalls()).toBe(0);

    setHidden(false);
    expect(fetchCalls()).toBe(1);
  });
});
