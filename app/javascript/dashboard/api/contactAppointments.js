/* global axios */
import ApiClient from './ApiClient';

class ContactAppointments extends ApiClient {
  constructor() {
    super('contacts', { accountScoped: true });
  }

  get(contactId) {
    return axios.get(`${this.url}/${contactId}/appointments`);
  }

  // Same body as funnel/move: `appointment` (expected_amount) or `attendance`
  // (realized_amount), pointing at the appointment by its `id`.
  update(conversationId, body) {
    return axios.patch(
      `${this.baseUrl()}/conversations/${conversationId}/appointments`,
      body
    );
  }
}

export default new ContactAppointments();
