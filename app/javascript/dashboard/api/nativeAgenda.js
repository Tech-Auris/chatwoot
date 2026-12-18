/* global axios */
import ApiClient from './ApiClient';

// The Agenda's own bookings and blocks (Prontuário Auris, Padrão plan). Times go
// as ISO 8601 with the offset.
class NativeAgendaAPI extends ApiClient {
  constructor() {
    super('appointments', { accountScoped: true });
  }

  // confirm, arrive, attend, no_show, cancel ({ reason }) or reschedule ({ starts_at, walk_in }).
  act(id, action, data = {}) {
    return axios.post(`${this.url}/${id}/${action}`, data);
  }

  // { from, to (yyyy-MM-dd), professional_id, clinic_unit_id, clinic_procedure_id }
  slots(params) {
    return axios.get(`${this.baseUrl()}/agenda/slots`, { params });
  }

  createBlock(data) {
    return axios.post(`${this.baseUrl()}/schedule_blocks`, data);
  }

  deleteBlock(id) {
    return axios.delete(`${this.baseUrl()}/schedule_blocks/${id}`);
  }
}

export default new NativeAgendaAPI();
