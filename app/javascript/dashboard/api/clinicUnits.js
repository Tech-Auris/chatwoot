import ApiClient from './ApiClient';

class ClinicUnitsAPI extends ApiClient {
  constructor() {
    super('clinic_units', { accountScoped: true });
  }
}

export default new ClinicUnitsAPI();
