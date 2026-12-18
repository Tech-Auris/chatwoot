import { reactive } from 'vue';
import VirtualClinicAPI from 'dashboard/api/virtualClinic';

// "What the agents are doing" (T01c): the runs going on, from the
// `auris_agents.activity` events (and the API, for a page opened mid-work).
// A run: `{ runId, conversation, steps, state }`; each step is
// `{ step_id, agent_key, state, label_key, label_args, started_at, finished_at }`.
// Done and stopped runs leave after FADE_MS; a failed one stays until the
// next question.
export const FADE_MS = 1500;
const FINAL = ['done', 'stopped', 'failed'];

export const activity = reactive({ runs: {} });

const runOf = event => {
  activity.runs[event.run_id] ||= {
    runId: event.run_id,
    conversation: event.conversation,
    steps: [],
    state: 'running',
  };
  return activity.runs[event.run_id];
};

export function applyActivity(event) {
  const run = runOf(event);
  const last = run.steps[run.steps.length - 1];
  if (last && !last.finished_at) last.finished_at = event.started_at;
  if (FINAL.includes(event.state)) {
    run.state = event.state;
    if (event.state !== 'failed') {
      setTimeout(() => {
        if (activity.runs[event.run_id]?.state === event.state) {
          delete activity.runs[event.run_id];
        }
      }, FADE_MS);
    }
    return;
  }
  run.state = 'running';
  run.steps.push(event);
}

const sameConversation = (run, type, id) =>
  run.conversation?.type === type && Number(run.conversation.id) === Number(id);

export const runsFor = (type, id) =>
  Object.values(activity.runs).filter(run => sameConversation(run, type, id));

// Clears a failed run of the conversation (a new question starts).
export const clearFailed = (type, id) =>
  runsFor(type, id)
    .filter(run => run.state === 'failed')
    .forEach(run => delete activity.runs[run.runId]);

// The agents working right now (for "trabalhando…" in the Equipe list).
export const workingAgents = () =>
  new Set(
    Object.values(activity.runs)
      .filter(run => run.state === 'running')
      .flatMap(run => run.steps.map(step => step.agent_key))
  );

// The page opened in the middle of the work.
export async function loadActivity(threadId) {
  const { data } = await VirtualClinicAPI.getActivity(threadId);
  data.runs.forEach(run => {
    activity.runs[run.run_id] = {
      runId: run.run_id,
      conversation: run.conversation,
      steps: run.steps,
      state: 'running',
    };
  });
}
