import AccessProfilesAPI from '../../api/accessProfiles';
import { throwErrorMessage } from 'dashboard/store/utils/api';

export const types = {
  SET_RECORDS: 'SET_RECORDS',
  ADD_RECORD: 'ADD_RECORD',
  EDIT_RECORD: 'EDIT_RECORD',
  DELETE_RECORD: 'DELETE_RECORD',
  SET_CATALOG: 'SET_CATALOG',
  SET_UI_FLAG: 'SET_UI_FLAG',
};

export const state = {
  records: [],
  catalog: { groups: [], capabilities: [] },
  uiFlags: { isFetching: false, isSaving: false, isDeleting: false },
};

export const getters = {
  getAccessProfiles: $state => $state.records,
  getCatalog: $state => $state.catalog,
  getUIFlags: $state => $state.uiFlags,
};

export const actions = {
  get: async ({ commit }) => {
    commit(types.SET_UI_FLAG, { isFetching: true });
    try {
      const { data } = await AccessProfilesAPI.get();
      commit(types.SET_RECORDS, data.payload);
    } finally {
      commit(types.SET_UI_FLAG, { isFetching: false });
    }
  },

  getCatalog: async ({ commit }) => {
    const { data } = await AccessProfilesAPI.catalog();
    commit(types.SET_CATALOG, {
      groups: data.groups,
      capabilities: data.payload,
    });
  },

  create: async ({ commit }, profile) => {
    commit(types.SET_UI_FLAG, { isSaving: true });
    try {
      const { data } = await AccessProfilesAPI.create({
        access_profile: profile,
      });
      commit(types.ADD_RECORD, data);
      return data;
    } catch (error) {
      return throwErrorMessage(error);
    } finally {
      commit(types.SET_UI_FLAG, { isSaving: false });
    }
  },

  update: async ({ commit }, { id, ...profile }) => {
    commit(types.SET_UI_FLAG, { isSaving: true });
    try {
      const { data } = await AccessProfilesAPI.update(id, {
        access_profile: profile,
      });
      commit(types.EDIT_RECORD, data);
      return data;
    } catch (error) {
      return throwErrorMessage(error);
    } finally {
      commit(types.SET_UI_FLAG, { isSaving: false });
    }
  },

  delete: async ({ commit }, id) => {
    commit(types.SET_UI_FLAG, { isDeleting: true });
    try {
      await AccessProfilesAPI.delete(id);
      commit(types.DELETE_RECORD, id);
    } catch (error) {
      throwErrorMessage(error);
    } finally {
      commit(types.SET_UI_FLAG, { isDeleting: false });
    }
  },
};

const byName = (a, b) => a.name.localeCompare(b.name);

export const mutations = {
  [types.SET_RECORDS]($state, records) {
    $state.records = records;
  },
  [types.ADD_RECORD]($state, record) {
    $state.records = [...$state.records, record].sort(byName);
  },
  [types.EDIT_RECORD]($state, record) {
    $state.records = $state.records
      .map(item => (item.id === record.id ? record : item))
      .sort(byName);
  },
  [types.DELETE_RECORD]($state, id) {
    $state.records = $state.records.filter(item => item.id !== id);
  },
  [types.SET_CATALOG]($state, catalog) {
    $state.catalog = catalog;
  },
  [types.SET_UI_FLAG]($state, uiFlags) {
    $state.uiFlags = { ...$state.uiFlags, ...uiFlags };
  },
};

export default { namespaced: true, state, getters, actions, mutations };
