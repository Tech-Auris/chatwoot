import ApiClient from './ApiClient';

class FlowVariablesAPI extends ApiClient {
  constructor() {
    super('flow_variables', { accountScoped: true });
  }
}

export default new FlowVariablesAPI();
