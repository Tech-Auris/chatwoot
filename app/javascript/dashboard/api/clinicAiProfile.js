/* global axios */
import ApiClient from './ApiClient';

class ClinicAiProfileAPI extends ApiClient {
  constructor() {
    super('clinic_ai_profile', { accountScoped: true });
  }

  // Only the name is editable (it's also the Clínica virtual secretary's).
  updateName(assistantName) {
    return axios.patch(this.url, { assistant_name: assistantName });
  }
}

export default new ClinicAiProfileAPI();
