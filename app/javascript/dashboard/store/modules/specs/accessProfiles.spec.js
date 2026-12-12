import axios from 'axios';
import { actions, getters, mutations, types } from '../accessProfiles';

global.axios = axios;
vi.mock('axios');

const commit = vi.fn();

describe('#accessProfiles', () => {
  beforeEach(() => {
    commit.mockClear();
  });

  describe('actions', () => {
    it('lists the profiles', async () => {
      axios.get.mockResolvedValue({ data: { payload: [{ id: 1 }] } });

      await actions.get({ commit });

      expect(commit.mock.calls).toEqual([
        [types.SET_UI_FLAG, { isFetching: true }],
        [types.SET_RECORDS, [{ id: 1 }]],
        [types.SET_UI_FLAG, { isFetching: false }],
      ]);
    });

    it('reads the catalog', async () => {
      axios.get.mockResolvedValue({
        data: { groups: ['modules'], payload: [{ key: 'module.home' }] },
      });

      await actions.getCatalog({ commit });

      expect(axios.get).toHaveBeenCalledWith(
        expect.stringContaining('/access_profiles/catalog')
      );
      expect(commit).toHaveBeenCalledWith(types.SET_CATALOG, {
        groups: ['modules'],
        capabilities: [{ key: 'module.home' }],
      });
    });

    it('creates a profile wrapped in access_profile', async () => {
      axios.post.mockResolvedValue({ data: { id: 2, name: 'Recepção' } });

      await actions.create({ commit }, { name: 'Recepção' });

      expect(axios.post).toHaveBeenCalledWith(
        expect.stringContaining('/access_profiles'),
        { access_profile: { name: 'Recepção' } }
      );
      expect(commit).toHaveBeenCalledWith(types.ADD_RECORD, {
        id: 2,
        name: 'Recepção',
      });
    });

    it('updates a profile', async () => {
      axios.patch.mockResolvedValue({ data: { id: 2, name: 'Outro' } });

      await actions.update({ commit }, { id: 2, name: 'Outro' });

      expect(axios.patch).toHaveBeenCalledWith(
        expect.stringContaining('/access_profiles/2'),
        { access_profile: { name: 'Outro' } }
      );
      expect(commit).toHaveBeenCalledWith(types.EDIT_RECORD, {
        id: 2,
        name: 'Outro',
      });
    });

    it('surfaces the API error on save', async () => {
      axios.post.mockRejectedValue({
        response: { data: { message: 'Nome já existe' } },
      });

      await expect(actions.create({ commit }, {})).rejects.toThrow(
        'Nome já existe'
      );
      expect(commit).toHaveBeenLastCalledWith(types.SET_UI_FLAG, {
        isSaving: false,
      });
    });

    it('deletes a profile', async () => {
      axios.delete.mockResolvedValue({});

      await actions.delete({ commit }, 2);

      expect(commit).toHaveBeenCalledWith(types.DELETE_RECORD, 2);
    });
  });

  describe('mutations', () => {
    it('keeps the records sorted by name', () => {
      const state = { records: [{ id: 1, name: 'B' }] };

      mutations[types.ADD_RECORD](state, { id: 2, name: 'A' });
      expect(state.records.map(record => record.id)).toEqual([2, 1]);

      mutations[types.EDIT_RECORD](state, { id: 2, name: 'C' });
      expect(state.records.map(record => record.id)).toEqual([1, 2]);

      mutations[types.DELETE_RECORD](state, 1);
      expect(state.records).toEqual([{ id: 2, name: 'C' }]);
    });
  });

  describe('getters', () => {
    it('returns the records and catalog', () => {
      const state = { records: [{ id: 1 }], catalog: { groups: [] } };

      expect(getters.getAccessProfiles(state)).toEqual([{ id: 1 }]);
      expect(getters.getCatalog(state)).toEqual({ groups: [] });
    });
  });
});
