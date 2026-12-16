import ApiClient from './ApiClient';

class ClinicAiProfileAPI extends ApiClient {
  constructor() {
    super('clinic_ai_profile', { accountScoped: true });
  }
}

export default new ClinicAiProfileAPI();
