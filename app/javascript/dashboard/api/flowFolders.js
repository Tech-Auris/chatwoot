import ApiClient from './ApiClient';

class FlowFoldersAPI extends ApiClient {
  constructor() {
    super('flow_folders', { accountScoped: true });
  }
}

export default new FlowFoldersAPI();
