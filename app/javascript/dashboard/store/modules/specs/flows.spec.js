import axios from 'axios';
import { actions, getters, mutations, types } from '../flows';

global.axios = axios;
vi.mock('axios');

const flow = (id, attrs = {}) => ({
  id,
  name: `Flow ${id}`,
  status: 'draft',
  ...attrs,
});

describe('#flows store', () => {
  const commit = vi.fn();
  const dispatch = vi.fn();

  beforeEach(() => {
    commit.mockClear();
    dispatch.mockClear();
    axios.get.mockReset();
    axios.post.mockReset();
    axios.patch.mockReset();
    axios.delete.mockReset();
  });

  describe('actions', () => {
    it('loads the list and the automations still to migrate', async () => {
      axios.get.mockResolvedValue({
        data: { payload: [flow(1)], automations_to_migrate: 3 },
      });

      await actions.get({ commit });

      expect(commit.mock.calls).toEqual([
        [types.SET_FLOW_UI_FLAG, { isFetching: true }],
        [types.SET_FLOWS, [flow(1)]],
        [types.SET_AUTOMATIONS_TO_MIGRATE, 3],
        [types.SET_FLOW_UI_FLAG, { isFetched: true }],
        [types.SET_FLOW_UI_FLAG, { isFetching: false }],
      ]);
    });

    it('keeps the list when loading fails', async () => {
      axios.get.mockRejectedValue(new Error('403'));

      await actions.get({ commit });

      expect(commit.mock.calls).toEqual([
        [types.SET_FLOW_UI_FLAG, { isFetching: true }],
        [types.SET_FLOW_UI_FLAG, { isFetching: false }],
      ]);
    });

    it('fetches one flow into the list', async () => {
      axios.get.mockResolvedValue({ data: flow(2, { draft_graph: {} }) });

      const result = await actions.show({ commit }, 2);

      expect(result.id).toBe(2);
      expect(commit).toHaveBeenCalledWith(
        types.UPSERT_FLOW,
        flow(2, { draft_graph: {} })
      );
    });

    it('creates a flow from a template and returns it', async () => {
      axios.post.mockResolvedValue({ data: flow(3) });

      const result = await actions.create(
        { commit },
        { name: 'Triagem', template: 'triagem_primeira_consulta' }
      );

      expect(axios.post).toHaveBeenCalledWith(
        expect.stringContaining('/flows'),
        { name: 'Triagem', template: 'triagem_primeira_consulta' }
      );
      expect(result).toEqual(flow(3));
      expect(commit).toHaveBeenCalledWith(types.UPSERT_FLOW, flow(3));
    });

    it('returns the updated flow', async () => {
      const updated = flow(1, { status: 'active' });
      axios.patch.mockResolvedValue({ data: updated });

      const result = await actions.update(
        { commit },
        { id: 1, status: 'active' }
      );

      expect(axios.patch).toHaveBeenCalledWith(
        expect.stringContaining('/flows/1'),
        { status: 'active' }
      );
      expect(result).toEqual(updated);
      expect(commit).toHaveBeenCalledWith(types.UPSERT_FLOW, updated);
    });

    it('rethrows the API error so the caller can read a stale lock', async () => {
      const error = { response: { status: 409, data: { error: 'stale' } } };
      axios.patch.mockRejectedValue(error);

      await expect(
        actions.update({ commit }, { id: 1, lock_version: 2 })
      ).rejects.toBe(error);
      expect(commit).toHaveBeenLastCalledWith(types.SET_FLOW_UI_FLAG, {
        isUpdating: false,
      });
    });

    it('deletes a flow', async () => {
      axios.delete.mockResolvedValue({});

      await actions.delete({ commit }, 5);

      expect(commit).toHaveBeenCalledWith(types.DELETE_FLOW, 5);
    });

    it('does not drop the flow when the API refuses to delete it', async () => {
      axios.delete.mockRejectedValue({ response: { status: 422 } });

      await expect(actions.delete({ commit }, 1)).rejects.toBeTruthy();
      expect(commit).not.toHaveBeenCalledWith(types.DELETE_FLOW, 1);
    });

    it('adds the duplicate to the list', async () => {
      axios.post.mockResolvedValue({
        data: flow(6, { name: 'Cópia de Flow 1' }),
      });

      const result = await actions.duplicate({ commit }, 1);

      expect(axios.post).toHaveBeenCalledWith(
        expect.stringContaining('/flows/1/duplicate')
      );
      expect(result.name).toBe('Cópia de Flow 1');
    });

    it('imports a flow and returns what it could not resolve', async () => {
      const unresolved = [{ kind: 'team', id: 9, name: 'Recepção' }];
      axios.post.mockResolvedValue({ data: { flow: flow(7), unresolved } });

      const exported = { format: 'aurischat-flow', version: 1, name: 'X' };
      const result = await actions.import({ commit }, exported);

      expect(axios.post).toHaveBeenCalledWith(
        expect.stringContaining('/flows/import'),
        { flow: exported }
      );
      expect(result).toEqual({ flow: flow(7), unresolved });
      expect(commit).toHaveBeenCalledWith(types.UPSERT_FLOW, flow(7));
    });

    it('loads the templates', async () => {
      const templates = [{ key: 'confirmacao_consulta', name: 'Confirmação' }];
      axios.get.mockResolvedValue({ data: { payload: templates } });

      await actions.getTemplates({ commit });

      expect(commit).toHaveBeenCalledWith(types.SET_FLOW_TEMPLATES, templates);
    });

    it('stops the executions and refreshes the flow counts', async () => {
      axios.post.mockResolvedValue({ data: { stopped: 3 } });

      const stopped = await actions.stopExecutions({ dispatch }, 1);

      expect(stopped).toBe(3);
      expect(dispatch).toHaveBeenCalledWith('show', 1);
    });

    it('migrates the automations and reloads the list', async () => {
      const report = {
        migrated: [{ rule_id: 1, flow_id: 7, name: 'Boas-vindas' }],
        skipped: [{ rule_id: 2, name: 'Antiga', reason: 'Invalid' }],
      };
      axios.post.mockResolvedValue({ data: report });

      const result = await actions.migrateAutomations({ commit, dispatch });

      expect(axios.post).toHaveBeenCalledWith(
        expect.stringContaining('/flows/migrate_automations')
      );
      expect(dispatch).toHaveBeenCalledWith('get');
      expect(result).toEqual(report);
      expect(commit.mock.calls).toEqual([
        [types.SET_FLOW_UI_FLAG, { isMigrating: true }],
        [types.SET_FLOW_UI_FLAG, { isMigrating: false }],
      ]);
    });
  });

  describe('getters', () => {
    const state = {
      records: [
        flow(1, { status: 'active' }),
        flow(2, { status: 'testing' }),
        flow(3, { status: 'paused' }),
        flow(4, { status: 'draft' }),
      ],
    };

    it('lists the flows as loaded', () => {
      expect(getters.getFlows(state).map(({ id }) => id)).toEqual([1, 2, 3, 4]);
    });

    it('counts the automations still to migrate', () => {
      expect(getters.getAutomationsToMigrate({ automationsToMigrate: 2 })).toBe(
        2
      );
    });

    it('lists the flows that start conversations: active and testing', () => {
      const getFlows = getters.getFlows(state);
      expect(
        getters.getActiveFlows(state, { getFlows }).map(({ id }) => id)
      ).toEqual([1, 2]);
    });

    it('finds a flow by id, also from a route param', () => {
      expect(getters.getFlow(state)('2').id).toBe(2);
      expect(getters.getFlow(state)(99)).toBeNull();
    });
  });

  describe('mutations', () => {
    it('replaces a flow already in the list and adds a new one', () => {
      const state = { records: [flow(1)] };

      mutations[types.UPSERT_FLOW](state, flow(1, { name: 'Renamed' }));
      mutations[types.UPSERT_FLOW](state, flow(2));

      expect(state.records).toEqual([flow(1, { name: 'Renamed' }), flow(2)]);
    });

    it('removes a deleted flow', () => {
      const state = { records: [flow(1), flow(2)] };

      mutations[types.DELETE_FLOW](state, 1);

      expect(state.records).toEqual([flow(2)]);
    });
  });
});
