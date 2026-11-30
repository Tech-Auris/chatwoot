import * as MutationHelpers from 'shared/helpers/vuex/mutationHelpers';
import FlowsAPI from '../../api/flows';

// Kept with the module rather than in the shared mutation-types: no other module commits them.
export const types = {
  SET_FLOW_UI_FLAG: 'SET_FLOW_UI_FLAG',
  SET_FLOWS: 'SET_FLOWS',
  UPSERT_FLOW: 'UPSERT_FLOW',
  DELETE_FLOW: 'DELETE_FLOW',
  SET_FLOW_TEMPLATES: 'SET_FLOW_TEMPLATES',
  SET_AUTOMATIONS_TO_MIGRATE: 'SET_AUTOMATIONS_TO_MIGRATE',
};

// Statuses a flow starts conversations in: the "Iniciar fluxo" pickers offer only these.
export const RUNNING_STATUSES = ['active', 'testing'];

export const state = {
  records: [],
  templates: [],
  // Standalone automation rules still in the account, waiting to become flows.
  automationsToMigrate: 0,
  uiFlags: {
    isFetching: false,
    isFetched: false,
    isCreating: false,
    isUpdating: false,
    isDeleting: false,
    isImporting: false,
    isMigrating: false,
  },
};

export const getters = {
  getFlows(_state) {
    return _state.records;
  },
  getActiveFlows(_state, _getters) {
    return _getters.getFlows.filter(flow =>
      RUNNING_STATUSES.includes(flow.status)
    );
  },
  getFlow: _state => id =>
    _state.records.find(flow => flow.id === Number(id)) || null,
  getTemplates(_state) {
    return _state.templates;
  },
  getAutomationsToMigrate(_state) {
    return _state.automationsToMigrate;
  },
  getUIFlags(_state) {
    return _state.uiFlags;
  },
};

export const actions = {
  get: async ({ commit }) => {
    commit(types.SET_FLOW_UI_FLAG, { isFetching: true });
    try {
      const { data } = await FlowsAPI.get();
      commit(types.SET_FLOWS, data.payload);
      commit(
        types.SET_AUTOMATIONS_TO_MIGRATE,
        data.automations_to_migrate || 0
      );
      commit(types.SET_FLOW_UI_FLAG, { isFetched: true });
    } catch (error) {
      // Ignore error
    } finally {
      commit(types.SET_FLOW_UI_FLAG, { isFetching: false });
    }
  },
  show: async ({ commit }, id) => {
    const { data } = await FlowsAPI.show(id);
    commit(types.UPSERT_FLOW, data);
    return data;
  },
  create: async ({ commit }, payload) => {
    commit(types.SET_FLOW_UI_FLAG, { isCreating: true });
    try {
      const { data } = await FlowsAPI.create(payload);
      commit(types.UPSERT_FLOW, data);
      return data;
    } finally {
      commit(types.SET_FLOW_UI_FLAG, { isCreating: false });
    }
  },
  // Rethrows the axios error as is: the editor reads the 409 (stale lock_version) and the 422.
  update: async ({ commit }, { id, ...payload }) => {
    commit(types.SET_FLOW_UI_FLAG, { isUpdating: true });
    try {
      const { data } = await FlowsAPI.update(id, payload);
      commit(types.UPSERT_FLOW, data);
      return data;
    } finally {
      commit(types.SET_FLOW_UI_FLAG, { isUpdating: false });
    }
  },
  delete: async ({ commit }, id) => {
    commit(types.SET_FLOW_UI_FLAG, { isDeleting: true });
    try {
      await FlowsAPI.delete(id);
      commit(types.DELETE_FLOW, id);
    } finally {
      commit(types.SET_FLOW_UI_FLAG, { isDeleting: false });
    }
  },
  duplicate: async ({ commit }, id) => {
    const { data } = await FlowsAPI.duplicate(id);
    commit(types.UPSERT_FLOW, data);
    return data;
  },
  import: async ({ commit }, exportedFlow) => {
    commit(types.SET_FLOW_UI_FLAG, { isImporting: true });
    try {
      const { data } = await FlowsAPI.import(exportedFlow);
      commit(types.UPSERT_FLOW, data.flow);
      return { flow: data.flow, unresolved: data.unresolved || [] };
    } finally {
      commit(types.SET_FLOW_UI_FLAG, { isImporting: false });
    }
  },
  // Each standalone automation rule becomes a flow; the list is fetched again to show them.
  migrateAutomations: async ({ commit, dispatch }) => {
    commit(types.SET_FLOW_UI_FLAG, { isMigrating: true });
    try {
      const { data } = await FlowsAPI.migrateAutomations();
      await dispatch('get');
      return { migrated: data.migrated || [], skipped: data.skipped || [] };
    } finally {
      commit(types.SET_FLOW_UI_FLAG, { isMigrating: false });
    }
  },
  export: async (_, id) => {
    const { data } = await FlowsAPI.export(id);
    return data;
  },
  getTemplates: async ({ commit }) => {
    const { data } = await FlowsAPI.templates();
    commit(types.SET_FLOW_TEMPLATES, data.payload);
    return data.payload;
  },
  // The counts on the row come from the flow, so it is fetched again after stopping.
  stopExecutions: async ({ dispatch }, id) => {
    const { data } = await FlowsAPI.stopExecutions(id);
    await dispatch('show', id);
    return data.stopped;
  },
};

export const mutations = {
  [types.SET_FLOW_UI_FLAG](_state, data) {
    _state.uiFlags = { ..._state.uiFlags, ...data };
  },
  [types.SET_FLOWS]: MutationHelpers.set,
  [types.UPSERT_FLOW]: MutationHelpers.setSingleRecord,
  [types.DELETE_FLOW]: MutationHelpers.destroy,
  [types.SET_FLOW_TEMPLATES](_state, templates) {
    _state.templates = templates;
  },
  [types.SET_AUTOMATIONS_TO_MIGRATE](_state, count) {
    _state.automationsToMigrate = count;
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
