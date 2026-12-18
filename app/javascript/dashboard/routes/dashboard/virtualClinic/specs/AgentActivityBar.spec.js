import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { mount } from '@vue/test-utils';
import AgentActivityBar from '../components/team/AgentActivityBar.vue';
import {
  activity,
  applyActivity,
  workingAgents,
  FADE_MS,
} from '../activityStore';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, vars) => (vars ? `${key} ${JSON.stringify(vars)}` : key),
  }),
}));
vi.mock('dashboard/api/virtualClinic', () => ({ default: {} }));
vi.mock('../composables/useAvatarArt', () => ({
  useAvatarArt: () => ({ face: () => '' }),
}));

const team = [
  { persona: 'manager', name: 'Helena' },
  { persona: 'secretary', name: 'Clara' },
];
const conversation = { type: 'ai_thread', id: 7 };
let clock = 100;
const event = (state, labelKey, agentKey = 'manager', labelArgs = {}) => {
  clock += 2;
  return {
    run_id: 55,
    conversation,
    step_id: `s${clock}`,
    agent_key: agentKey,
    state,
    label_key: labelKey,
    label_args: labelArgs,
    started_at: clock,
    finished_at: ['done', 'stopped', 'failed'].includes(state) ? clock : null,
  };
};
const mountBar = () =>
  mount(AgentActivityBar, {
    props: { threadId: 7, team },
    global: {
      stubs: {
        Icon: true,
        Button: {
          emits: ['click'],
          template:
            '<button data-test="activity-stop" @click="$emit(\'click\')" />',
        },
      },
    },
  });

describe('AgentActivityBar', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    Object.keys(activity.runs).forEach(key => delete activity.runs[key]);
  });
  afterEach(() => vi.useRealTimers());

  it('shows the current step and changes it with each tool, then leaves after done', async () => {
    const wrapper = mountBar();
    expect(wrapper.find('[data-test="agent-activity"]').exists()).toBe(false);

    applyActivity(event('thinking', 'AURIS_AGENTS.ACTIVITY.UNDERSTANDING'));
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="activity-text"]').text()).toContain(
      'AURIS_AGENTS.ACTIVITY.UNDERSTANDING'
    );

    applyActivity(event('tool', 'AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE'));
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="activity-text"]').text()).toContain(
      'AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE'
    );

    applyActivity(event('done', null));
    await wrapper.vm.$nextTick();
    vi.advanceTimersByTime(FADE_MS);
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="agent-activity"]').exists()).toBe(false);
  });

  it('shows both faces and "Helena e Clara" when Helena asks Clara', async () => {
    const wrapper = mountBar();
    applyActivity(event('thinking', 'AURIS_AGENTS.ACTIVITY.UNDERSTANDING'));
    applyActivity(
      event('asking', 'AURIS_AGENTS.ACTIVITY.ASKING', 'manager', {
        name: 'Clara',
      })
    );
    applyActivity(
      event('tool', 'AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE', 'secretary')
    );
    await wrapper.vm.$nextTick();

    expect(wrapper.findAll('[data-test="agent-avatar"]')).toHaveLength(2);
    expect(wrapper.text()).toContain(
      'AURIS_AGENTS.ACTIVITY.TWO {"first":"Helena","second":"Clara"}'
    );
    expect(workingAgents()).toEqual(new Set(['manager', 'secretary']));
  });

  it('lists the steps with their time and stops from the bar', async () => {
    const wrapper = mountBar();
    applyActivity(event('thinking', 'AURIS_AGENTS.ACTIVITY.UNDERSTANDING'));
    applyActivity(event('tool', 'AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE'));
    await wrapper.vm.$nextTick();

    await wrapper.find('button[aria-expanded]').trigger('click');
    const steps = wrapper.find('[data-test="activity-steps"]').text();
    expect(steps).toContain('Helena · AURIS_AGENTS.ACTIVITY.UNDERSTANDING');
    expect(steps).toContain('AURIS_AGENTS.ACTIVITY.SECONDS {"count":2}');

    await wrapper.find('[data-test="activity-stop"]').trigger('click');
    expect(wrapper.emitted('stop')).toHaveLength(1);

    applyActivity(event('stopped', null));
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="activity-text"]').text()).toContain(
      'AURIS_AGENTS.ACTIVITY.STOPPED'
    );
  });

  it('says it is waiting for the approval, and offers a retry when it fails', async () => {
    const wrapper = mountBar();
    applyActivity(
      event('waiting_approval', 'AURIS_AGENTS.ACTIVITY.WAITING_APPROVAL')
    );
    await wrapper.vm.$nextTick();
    expect(wrapper.find('[data-test="activity-waiting"]').exists()).toBe(true);

    applyActivity(event('failed', null));
    await wrapper.vm.$nextTick();
    vi.advanceTimersByTime(FADE_MS);
    await wrapper.find('[data-test="activity-retry"]').trigger('click');
    expect(wrapper.emitted('retry')).toHaveLength(1);
  });
});
