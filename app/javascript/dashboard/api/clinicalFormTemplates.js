import ApiClient from './ApiClient';

// Configurações › Clínica › Modelos do prontuário.
class ClinicalFormTemplatesAPI extends ApiClient {
  constructor() {
    super('clinical_form_templates', { accountScoped: true });
  }
}

export default new ClinicalFormTemplatesAPI();
