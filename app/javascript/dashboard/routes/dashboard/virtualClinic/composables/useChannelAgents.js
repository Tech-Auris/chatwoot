import { ref } from 'vue';
import InternalChatChannelsAPI from 'dashboard/api/internalChatChannels';

// The Auris Agents teammates in each internal chat channel (T16), shared by
// the channel settings (add and remove) and the editor (who can be mentioned
// with @). Only for accounts with Auris Agents: the API is a 404 otherwise.
const byChannel = ref({});

export function useChannelAgents() {
  const load = async channelId => {
    try {
      const { data } = await InternalChatChannelsAPI.getAgents(channelId);
      byChannel.value = { ...byChannel.value, [channelId]: data };
    } catch {
      byChannel.value = { ...byChannel.value, [channelId]: [] };
    }
  };

  const add = async (channelId, agentKey) => {
    await InternalChatChannelsAPI.addAgent(channelId, agentKey);
    await load(channelId);
  };

  const remove = async (channelId, agentKey) => {
    await InternalChatChannelsAPI.removeAgent(channelId, agentKey);
    await load(channelId);
  };

  const agentsOf = channelId => byChannel.value[channelId] || [];

  return { load, add, remove, agentsOf };
}
