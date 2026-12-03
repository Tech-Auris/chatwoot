import * as MutationHelpers from 'shared/helpers/vuex/mutationHelpers';
import FlowsAPI from '../../api/flows';
import FlowFoldersAPI from '../../api/flowFolders';
import FlowVariablesAPI from '../../api/flowVariables';

// Kept with the module rather than in the shared mutation-types: no other module commits them.
export const types = {
  SET_FLOW_UI_FLAG: 'SET_FLOW_UI_FLAG',
  SET_FLOWS: 'SET_FLOWS',
  UPSERT_FLOW: 'UPSERT_FLOW',
  DELETE_FLOW: 'DELETE_FLOW',
  SET_FLOW_TEMPLATES: 'SET_FLOW_TEMPLATES',
  SET_FLOW_FOLDERS: 'SET_FLOW_FOLDERS',
  UPSERT_FLOW_FOLDER: 'UPSERT_FLOW_FOLDER',
  SET_FLOW_VARIABLES: 'SET_FLOW_VARIABLES',
  UPSERT_FLOW_VARIABLE: 'UPSERT_FLOW_VARIABLE',
  DELETE_FLOW_VARIABLE: 'DELETE_FLOW_VARIABLE',
};

// Statuses a flow starts conversations in: the "Iniciar fluxo" pickers offer only these.
export const RUNNING_STATUSES = ['active', 'testing'];

export const state = {
  records: [],
  templates: [],
  folders: [],
  variables: [],
  uiFlags: {
    isFetching: false,
    isFetched: false,
    isCreating: false,
    isUpdating: false,
    isDeleting: false,
    isImporting: false,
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
  getFolders(_state) {
    return _state.folders;
  },
  getVariables(_state) {
    return _state.variables;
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
  // Like n8n: archiving takes a flow out of the list (and stops it); only then it can be deleted.
  archive: async ({ commit }, id) => {
    const { data } = await FlowsAPI.archive(id);
    commit(types.UPSERT_FLOW, data);
    return data;
  },
  unarchive: async ({ commit }, id) => {
    const { data } = await FlowsAPI.unarchive(id);
    commit(types.UPSERT_FLOW, data);
    return data;
  },
  duplicate: async ({ commit }, id) => {
    const { data } = await FlowsAPI.duplicate(id);
    commit(types.UPSERT_FLOW, data);
    return data;
  },
  import: async ({ commit }, { flow: exportedFlow, folderId }) => {
    commit(types.SET_FLOW_UI_FLAG, { isImporting: true });
    try {
      const { data } = await FlowsAPI.import(exportedFlow, folderId);
      commit(types.UPSERT_FLOW, data.flow);
      return { flow: data.flow, unresolved: data.unresolved || [] };
    } finally {
      commit(types.SET_FLOW_UI_FLAG, { isImporting: false });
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
  getFolders: async ({ commit }) => {
    const { data } = await FlowFoldersAPI.get();
    commit(types.SET_FLOW_FOLDERS, data.payload);
  },
  getVariables: async ({ commit }) => {
    const { data } = await FlowVariablesAPI.get();
    commit(types.SET_FLOW_VARIABLES, data.payload);
  },
  createVariable: async ({ commit }, payload) => {
    const { data } = await FlowVariablesAPI.create(payload);
    commit(types.UPSERT_FLOW_VARIABLE, data);
    return data;
  },
  updateVariable: async ({ commit }, { id, ...payload }) => {
    const { data } = await FlowVariablesAPI.update(id, payload);
    commit(types.UPSERT_FLOW_VARIABLE, data);
    return data;
  },
  deleteVariable: async ({ commit }, id) => {
    await FlowVariablesAPI.delete(id);
    commit(types.DELETE_FLOW_VARIABLE, id);
  },
  createFolder: async ({ commit }, payload) => {
    const { data } = await FlowFoldersAPI.create(payload);
    commit(types.UPSERT_FLOW_FOLDER, data);
    return data;
  },
  renameFolder: async ({ commit }, { id, name }) => {
    const { data } = await FlowFoldersAPI.update(id, { name });
    commit(types.UPSERT_FLOW_FOLDER, data);
  },
  // What the folder held moves to its parent, so both lists are fetched again.
  deleteFolder: async ({ dispatch }, id) => {
    await FlowFoldersAPI.delete(id);
    await Promise.all([dispatch('getFolders'), dispatch('get')]);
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
  [types.SET_FLOW_FOLDERS](_state, folders) {
    _state.folders = folders;
  },
  [types.UPSERT_FLOW_FOLDER](_state, folder) {
    _state.folders = [
      ..._state.folders.filter(item => item.id !== folder.id),
      folder,
    ].sort((a, b) => a.name.localeCompare(b.name));
  },
  [types.SET_FLOW_VARIABLES](_state, variables) {
    _state.variables = variables;
  },
  [types.UPSERT_FLOW_VARIABLE](_state, variable) {
    _state.variables = [
      ..._state.variables.filter(item => item.id !== variable.id),
      variable,
    ].sort((a, b) => a.key.localeCompare(b.key));
  },
  [types.DELETE_FLOW_VARIABLE](_state, id) {
    _state.variables = _state.variables.filter(item => item.id !== id);
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
