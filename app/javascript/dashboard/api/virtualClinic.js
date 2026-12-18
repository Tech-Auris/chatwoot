/* global axios */
import ApiClient from './ApiClient';

class VirtualClinicAPI extends ApiClient {
  constructor() {
    super('virtual_clinic', { accountScoped: true, apiVersion: 'v2' });
  }

  // `{ ai_team: { visible, enabled, missing, members } }`
  getConfig() {
    const request = axios.get(`${this.url}/config`);
    this.assetsVersion = request.then(({ data }) => data.assets_version);
    return request;
  }

  // One PNG of the clinic art (served only to logged-in users). The art
  // version goes in the URL: browsers keep the art cached until new art is
  // uploaded.
  async getAsset(path) {
    if (!this.assetsVersion) this.getConfig();
    const { data } = await axios.get(`${this.url}/assets/${path}`, {
      params: { v: await this.assetsVersion },
      responseType: 'blob',
    });
    return data;
  }

  // `{ secretary: { active_conversations, in_follow_up },
  //    manager: { month: { leads, appointments, conversion_rate } } }`
  getStatus() {
    return axios.get(`${this.url}/status`);
  }

  // `{ persona, thread_id, messages }`
  getThread(persona) {
    return axios.get(`${this.url}/threads/${persona}`);
  }

  // `{ messages: [question, pendingAnswer] }`; 429 over the daily limit.
  sendMessage(persona, content) {
    return axios.post(`${this.url}/threads/${persona}/messages`, { content });
  }

  resetThread(persona) {
    return axios.post(`${this.url}/threads/${persona}/reset`);
  }

  // What the agents are doing now in a conversation (T01c): `{ runs }`.
  getActivity(threadId) {
    return axios.get(`${this.url}/activity`, {
      params: { conversation_type: 'ai_thread', conversation_id: threadId },
    });
  }

  // The conversation was seen (an answer arrived while it was open).
  readThread(persona) {
    return axios.post(`${this.url}/threads/${persona}/read`);
  }

  // The person's own job in the clinic, next to their name in the Equipe list.
  saveProfileTitle(title) {
    return axios.patch(`${this.url}/profile`, { title });
  }

  // `{ layout, updated_at, updated_by }`; `layout` is null for the default.
  getLayout() {
    return axios.get(`${this.url}/layout`);
  }

  saveLayout(layout) {
    return axios.put(`${this.url}/layout`, { layout });
  }

  resetLayout() {
    return axios.delete(`${this.url}/layout`);
  }

  // `{ alerts, counts }`: what the AI team raised its hand for.
  getAlerts() {
    return axios.get(`${this.url}/alerts`);
  }

  acknowledgeAlerts(persona) {
    return axios.post(`${this.url}/alerts/acknowledge`, { persona });
  }

  // `{ paths }`: every file of the pack the editor can use.
  // The summaries the user wants from Helena or Luciano (`persona`):
  // `{ daily, weekly, monthly, hour }`.
  getSummary(persona) {
    return axios.get(`${this.url}/summary`, { params: { persona } });
  }

  saveSummary(persona, summary) {
    return axios.put(`${this.url}/summary`, { ...summary, persona });
  }

  listAssets() {
    return axios.get(`${this.url}/assets`);
  }

  updateSettings(settings) {
    return axios.patch(`${this.url}/settings`, settings);
  }

  // `{ skills, tools, agents }`: Auris skills (read-only) and the clinic's.
  getSkills() {
    return axios.get(`${this.url}/skills`);
  }

  // `{ name, instructions, tool_keys, agent_keys }`; 403 `plan_required` on Free.
  saveSkill(skill) {
    return skill.id
      ? axios.patch(`${this.url}/skills/${skill.id}`, skill)
      : axios.post(`${this.url}/skills`, skill);
  }

  deleteSkill(id) {
    return axios.delete(`${this.url}/skills/${id}`);
  }

  // `{ agents, templates, skills, roles }`: the AI team and what a new agent starts from.
  getAgents() {
    return axios.get(`${this.url}/agents`);
  }

  // A clinic agent (`key` when editing); 403 `plan_required` on Free.
  saveAgent({ key, ...agent }) {
    return key
      ? axios.patch(`${this.url}/agents/${key}`, agent)
      : axios.post(`${this.url}/agents`, agent);
  }

  deleteAgent(key) {
    return axios.delete(`${this.url}/agents/${key}`);
  }

  // "O que a IA lembra": `{ memories, limit, count }`.
  getMemories() {
    return axios.get(`${this.url}/memories`);
  }

  // `{ text, scope }`; 403 `plan_required` on Free.
  saveMemory({ id, ...memory }) {
    return id
      ? axios.patch(`${this.url}/memories/${id}`, memory)
      : axios.post(`${this.url}/memories`, memory);
  }

  deleteMemory(id) {
    return axios.delete(`${this.url}/memories/${id}`);
  }

  // `{ routines, limit }`: the routines of this person (all of them for administrators).
  getRoutines() {
    return axios.get(`${this.url}/routines`);
  }

  // A routine the AI proposed, confirmed by the person; 403 on Free.
  createRoutine(routine) {
    return axios.post(`${this.url}/routines`, routine);
  }

  // `status`: 'active' or 'paused'.
  setRoutineStatus(id, status) {
    return axios.patch(`${this.url}/routines/${id}`, { status });
  }

  deleteRoutine(id) {
    return axios.delete(`${this.url}/routines/${id}`);
  }

  // `{ runs }`: what the AI did on its own (`kind`: routine, task, handoff).
  getRuns(params = {}) {
    return axios.get(`${this.url}/runs`, { params });
  }

  // Rooms with people and AI teammates (T16).
  getRooms() {
    return axios.get(`${this.url}/rooms`);
  }

  getRoom(id) {
    return axios.get(`${this.url}/rooms/${id}`);
  }

  createRoom(room) {
    return axios.post(`${this.url}/rooms`, room);
  }

  deleteRoom(id) {
    return axios.delete(`${this.url}/rooms/${id}`);
  }

  postRoomMessage(id, content) {
    return axios.post(`${this.url}/rooms/${id}/messages`, { content });
  }

  // Charts pinned to the panel (T14): the card asks the data again on open.
  getPins() {
    return axios.get(`${this.url}/pins`);
  }

  pinChart(messageId, chartIndex) {
    return axios.post(`${this.url}/pins`, {
      message_id: messageId,
      chart_index: chartIndex,
    });
  }

  unpin(id) {
    return axios.delete(`${this.url}/pins/${id}`);
  }

  getPinData(id) {
    return axios.get(`${this.url}/pins/${id}/data`);
  }

  // Writes the AI team asked for (T10): `{ ids }` for given cards, else the
  // pending ones. Each pending item comes with a one-use `token`.
  getPendingActions(params = {}) {
    return axios.get(`${this.url}/pending_actions`, { params });
  }

  approvePendingAction(id, token, params = undefined) {
    return axios.post(`${this.url}/pending_actions/${id}/approve`, {
      token,
      params,
    });
  }

  refusePendingAction(id, token) {
    return axios.post(`${this.url}/pending_actions/${id}/refuse`, { token });
  }

  // Stop (T06): the answer ends before its next tool call.
  stopAnswer(persona, messageId) {
    return axios.post(`${this.url}/threads/${persona}/stop`, {
      message_id: messageId,
    });
  }

  stopRun(id) {
    return axios.post(`${this.url}/runs/${id}/stop`);
  }

  // "Contratar" on a padlocked feature: registers the interest, no payment.
  registerUpgradeInterest(feature) {
    return axios.post(`${this.url}/upgrade_interest`, { feature });
  }
}

export default new VirtualClinicAPI();
