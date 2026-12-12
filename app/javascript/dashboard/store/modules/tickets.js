import { throwErrorMessage } from 'dashboard/store/utils/api';
import * as types from '../mutation-types';
import TicketsAPI from '../../api/tickets';

// Feedback tickets (ClickUp integration). Meus Tickets consumes `records` +
// `meta`; the notifications side of the module keeps a lightweight
// `unreadCount` incremented by the ActionCable listener and reset when the
// operator visits the Meus Tickets route (see `markSeen`).
const state = {
  records: [],
  meta: {
    totalCount: 0,
    currentPage: 1,
    perPage: 25,
  },
  currentStatusFilter: null,
  unreadCount: 0,
  // Tickets of the account waiting for approval (manager approval), from the
  // server so the menu badge survives a reload.
  pendingApprovalCount: 0,
  uiFlags: {
    fetchingList: false,
    fetchingItem: false,
    creatingItem: false,
    addingComment: false,
    decidingItem: false,
  },
};

const getters = {
  getRecords(_state) {
    return _state.records;
  },
  getMeta(_state) {
    return _state.meta;
  },
  getUIFlags(_state) {
    return _state.uiFlags;
  },
  getUnreadCount(_state) {
    return _state.unreadCount;
  },
  getPendingApprovalCount(_state) {
    return _state.pendingApprovalCount;
  },
  // Menu badge for approvers: unread updates plus tickets waiting for them.
  getApproverMenuCount(_state) {
    return _state.unreadCount + _state.pendingApprovalCount;
  },
  getRecordById: _state => id =>
    _state.records.find(t => Number(t.id) === Number(id)) || null,
};

const actions = {
  create: async ({ commit }, payload) => {
    commit(types.default.SET_TICKETS_UI_FLAG, { creatingItem: true });
    try {
      const response = await TicketsAPI.create(payload);
      commit(types.default.SET_TICKETS_UI_FLAG, { creatingItem: false });
      commit(types.default.ADD_TICKET, response.data);
      return response.data;
    } catch (error) {
      commit(types.default.SET_TICKETS_UI_FLAG, { creatingItem: false });
      return throwErrorMessage(error);
    }
  },
  addComment: async ({ commit }, { id, comment }) => {
    commit(types.default.SET_TICKETS_UI_FLAG, { addingComment: true });
    try {
      await TicketsAPI.addComment(id, { comment });
      commit(types.default.SET_TICKETS_UI_FLAG, { addingComment: false });
    } catch (error) {
      commit(types.default.SET_TICKETS_UI_FLAG, { addingComment: false });
      return throwErrorMessage(error);
    }
    return true;
  },
  fetchAll: async (
    { commit },
    { page = 1, status, approvalStatus, hideFinished } = {}
  ) => {
    commit(types.default.SET_TICKETS_UI_FLAG, { fetchingList: true });
    try {
      const response = await TicketsAPI.fetchAll({
        page,
        status,
        approvalStatus,
        hideFinished,
      });
      const { payload = [], meta = {} } = response.data || {};
      commit(types.default.SET_TICKETS, payload);
      commit(
        types.default.SET_TICKETS_PENDING_APPROVAL_COUNT,
        meta.pending_approval_count ?? 0
      );
      commit(types.default.SET_TICKETS_META, {
        totalCount: meta.total_count ?? payload.length,
        currentPage: meta.current_page ?? page,
        perPage: meta.per_page ?? 25,
      });
      commit(types.default.SET_TICKETS_STATUS_FILTER, status || null);
      commit(types.default.SET_TICKETS_UI_FLAG, { fetchingList: false });
      return { payload, meta };
    } catch (error) {
      commit(types.default.SET_TICKETS_UI_FLAG, { fetchingList: false });
      return throwErrorMessage(error);
    }
  },
  fetch: async ({ commit }, id) => {
    commit(types.default.SET_TICKETS_UI_FLAG, { fetchingItem: true });
    try {
      const response = await TicketsAPI.fetch(id);
      commit(types.default.UPSERT_TICKET, response.data);
      commit(types.default.SET_TICKETS_UI_FLAG, { fetchingItem: false });
      return response.data;
    } catch (error) {
      commit(types.default.SET_TICKETS_UI_FLAG, { fetchingItem: false });
      return throwErrorMessage(error);
    }
  },
  fetchPendingCount: async ({ commit }) => {
    const response = await TicketsAPI.pendingCount();
    commit(
      types.default.SET_TICKETS_PENDING_APPROVAL_COUNT,
      response.data?.pending_approval_count ?? 0
    );
  },
  // Approver actions on a pending ticket: `update` saves edited texts,
  // `approve` sends it to Auris (with the edits), `reject` needs a reason.
  decide: async ({ commit, dispatch }, { id, action, payload }) => {
    commit(types.default.SET_TICKETS_UI_FLAG, { decidingItem: true });
    try {
      const request = {
        update: () => TicketsAPI.updateTexts(id, payload),
        approve: () => TicketsAPI.approve(id, payload),
        reject: () => TicketsAPI.reject(id, payload),
      }[action];
      const response = await request();
      commit(types.default.UPSERT_TICKET, response.data);
      if (action !== 'update') dispatch('fetchPendingCount');
      return response.data;
    } catch (error) {
      return throwErrorMessage(error);
    } finally {
      commit(types.default.SET_TICKETS_UI_FLAG, { decidingItem: false });
    }
  },
  // Called by the ActionCable listener when a ticket changed (ClickUp
  // webhook, approval, new ticket waiting for approval). `notify`
  // differentiates the loud transitions from routine ones.
  updateFromWebsocket: ({ commit, dispatch }, { ticket, notify }) => {
    commit(types.default.UPSERT_TICKET, ticket);
    if (notify) commit(types.default.INCREMENT_UNREAD_TICKETS);
    dispatch('fetchPendingCount').catch(() => {});
  },
  markSeen: ({ commit }) => {
    commit(types.default.RESET_UNREAD_TICKETS);
  },
};

const mutations = {
  [types.default.SET_TICKETS_UI_FLAG](_state, data) {
    _state.uiFlags = { ..._state.uiFlags, ...data };
  },
  [types.default.SET_TICKETS](_state, records) {
    _state.records = records;
  },
  [types.default.SET_TICKETS_META](_state, meta) {
    _state.meta = { ..._state.meta, ...meta };
  },
  [types.default.SET_TICKETS_STATUS_FILTER](_state, status) {
    _state.currentStatusFilter = status;
  },
  [types.default.ADD_TICKET](_state, ticket) {
    // Push newest to the front so the operator sees the ticket they just
    // filed at the top of Meus Tickets on their next visit.
    _state.records = [
      ticket,
      ..._state.records.filter(t => t.id !== ticket.id),
    ];
  },
  [types.default.UPSERT_TICKET](_state, ticket) {
    const idx = _state.records.findIndex(t => t.id === ticket.id);
    if (idx === -1) {
      _state.records = [ticket, ..._state.records];
    } else {
      const next = [..._state.records];
      next[idx] = { ..._state.records[idx], ...ticket };
      _state.records = next;
    }
  },
  [types.default.SET_TICKETS_PENDING_APPROVAL_COUNT](_state, count) {
    _state.pendingApprovalCount = count;
  },
  [types.default.INCREMENT_UNREAD_TICKETS](_state) {
    _state.unreadCount += 1;
  },
  [types.default.RESET_UNREAD_TICKETS](_state) {
    _state.unreadCount = 0;
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
