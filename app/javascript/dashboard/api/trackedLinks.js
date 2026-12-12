import ApiClient from './ApiClient';

class TrackedLinksAPI extends ApiClient {
  constructor() {
    super('tracked_links', { accountScoped: true });
  }
}

export default new TrackedLinksAPI();
