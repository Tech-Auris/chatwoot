import AuthAPI from '../api/auth';
import BaseActionCableConnector from '../../shared/helpers/BaseActionCableConnector';
import DashboardAudioNotificationHelper from './AudioAlerts/DashboardAudioNotificationHelper';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { emitter } from 'shared/helpers/mitt';
import { useImpersonation } from 'dashboard/composables/useImpersonation';
import { pendingGroupNavigation } from 'dashboard/helper/pendingGroupNavigation';
import { useCallsStore } from 'dashboard/stores/calls';
import {
  applyOutboundAnswer,
  cleanupWhatsappSession,
  isLocalWhatsappCall,
} from 'dashboard/composables/useWhatsappCallSession';
import { VOICE_CALL_PROVIDERS } from 'dashboard/helper/inbox';
import { VOICE_CALL_DIRECTION } from 'dashboard/components-next/message/constants';
import { applyActivity } from 'dashboard/routes/dashboard/virtualClinic/activityStore';

const { isImpersonating } = useImpersonation();

class ActionCableConnector extends BaseActionCableConnector {
  constructor(app, pubsubToken) {
    const { websocketURL = '' } = window.chatwootConfig || {};
    super(app, pubsubToken, websocketURL);
    this.CancelTyping = [];
    this.events = {
      'message.created': this.onMessageCreated,
      'message.updated': this.onMessageUpdated,
      'conversation.created': this.onConversationCreated,
      'conversation.status_changed': this.onStatusChange,
      'user:logout': this.onLogout,
      'page:reload': this.onReload,
      'assignee.changed': this.onAssigneeChanged,
      'conversation.hidden': this.onConversationHidden,
      'conversation.typing_on': this.onTypingOn,
      'conversation.typing_off': this.onTypingOff,
      'conversation.recording': this.onRecording,
      'conversation.contact_changed': this.onConversationContactChange,
      'presence.update': this.onPresenceUpdate,
      'contact.deleted': this.onContactDelete,
      'contact.updated': this.onContactUpdate,
      'patient.updated': this.onPatientUpdated,
      'contact.group_synced': this.onContactGroupSynced,
      'conversation.mentioned': this.onConversationMentioned,
      'notification.created': this.onNotificationCreated,
      'notification.deleted': this.onNotificationDeleted,
      'notification.updated': this.onNotificationUpdated,
      'operations_notification.created': this.onOperationsNotificationCreated,
      'conversation.read': this.onConversationRead,
      'conversation.updated': this.onConversationUpdated,
      'account.cache_invalidated': this.onCacheInvalidate,
      'account.enrichment_completed': this.onEnrichmentCompleted,
      'inbox.provider_connection_updated':
        this.onInboxProviderConnectionUpdated,
      'feature_access.changed': this.onFeatureAccessChanged,
      'copilot.message.created': this.onCopilotMessageCreated,
      'scheduled_message.created': this.onScheduledMessageCreated,
      'scheduled_message.updated': this.onScheduledMessageUpdated,
      'scheduled_message.deleted': this.onScheduledMessageDeleted,
      'recurring_scheduled_message.created':
        this.onRecurringScheduledMessageCreated,
      'recurring_scheduled_message.updated':
        this.onRecurringScheduledMessageUpdated,
      'recurring_scheduled_message.deleted':
        this.onRecurringScheduledMessageDeleted,
      'virtual_clinic.message.updated': this.onVirtualClinicMessageUpdated,
      'virtual_clinic.activity': this.onVirtualClinicActivity,
      'auris_agents.activity': this.onAurisAgentsActivity,
      'virtual_clinic.message.delta': this.onVirtualClinicMessageDelta,
      'virtual_clinic.alerts.updated': this.onVirtualClinicAlertsUpdated,
      'virtual_clinic.message.created': this.onVirtualClinicMessageCreated,
      'virtual_clinic.run.updated': this.onVirtualClinicRunUpdated,
      'virtual_clinic.room.message': this.onVirtualClinicRoomMessage,
      'virtual_clinic.room.updated': this.onVirtualClinicRoomMessage,
      'internal_chat.channel.updated': this.onInternalChatChannelUpdated,
      'internal_chat.message.created': this.onInternalChatMessageCreated,
      'internal_chat.message.updated': this.onInternalChatMessageUpdated,
      'internal_chat.message.deleted': this.onInternalChatMessageDeleted,
      'internal_chat.typing_on': this.onInternalChatTypingOn,
      'internal_chat.typing_off': this.onInternalChatTypingOff,
      'internal_chat.reaction.created': this.onInternalChatReactionCreated,
      'internal_chat.reaction.deleted': this.onInternalChatReactionDeleted,
      'internal_chat.poll.voted': this.onInternalChatPollVoted,
      'voice_call.incoming': this.onVoiceCallIncoming,
      'voice_call.outbound_connected': this.onVoiceCallOutboundConnected,
      'voice_call.outbound_accepted': this.onVoiceCallOutboundAccepted,
      'voice_call.ended': this.onVoiceCallEnded,
      'ticket.updated': this.onTicketUpdated,
      'meta_template.status_updated': this.onMetaTemplateStatusUpdated,
      'flow_execution.updated': this.onFlowExecutionUpdated,
      'flow_assistant.reply': this.onFlowAssistantReply,
    };
  }

  // eslint-disable-next-line class-methods-use-this
  onReconnect = () => {
    emitter.emit(BUS_EVENTS.WEBSOCKET_RECONNECT);
  };

  // eslint-disable-next-line class-methods-use-this
  onDisconnected = () => {
    emitter.emit(BUS_EVENTS.WEBSOCKET_DISCONNECT);
  };

  isAValidEvent = data => {
    return this.app.$store.getters.getCurrentAccountId === data.account_id;
  };

  onMessageUpdated = data => {
    this.app.$store.dispatch('updateMessage', data);
  };

  onPresenceUpdate = data => {
    if (isImpersonating.value) return;
    this.app.$store.dispatch('contacts/updatePresence', data.contacts);
    this.app.$store.dispatch('agents/updatePresence', data.users);
    this.app.$store.dispatch('setCurrentUserAvailability', data.users);
  };

  onConversationContactChange = payload => {
    const { meta = {}, id: conversationId } = payload;
    const { sender } = meta || {};
    if (conversationId) {
      this.app.$store.dispatch('updateConversationContact', {
        conversationId,
        ...sender,
      });
    }
  };

  onAssigneeChanged = payload => {
    const { id } = payload;
    if (id) {
      this.app.$store.dispatch('updateConversation', payload);
    }
    this.fetchConversationStats();
  };

  // The member's access profile no longer lets them see the conversation.
  onConversationHidden = ({ id }) => {
    this.app.$store.dispatch('removeConversation', id);
    this.fetchConversationStats();
  };

  onConversationCreated = data => {
    this.app.$store.dispatch('addConversation', data);
    this.fetchConversationStats();

    const pendingJid = pendingGroupNavigation.consume();
    if (pendingJid && data.meta?.sender?.identifier === pendingJid) {
      emitter.emit(BUS_EVENTS.NAVIGATE_TO_GROUP, { conversationId: data.id });
    } else if (pendingJid) {
      pendingGroupNavigation.set(pendingJid);
    }
  };

  onConversationRead = data => {
    this.app.$store.dispatch('updateConversation', data);
  };

  // eslint-disable-next-line class-methods-use-this
  onLogout = () => AuthAPI.logout();

  onMessageCreated = data => {
    const {
      conversation: { last_activity_at: lastActivityAt },
      conversation_id: conversationId,
    } = data;
    DashboardAudioNotificationHelper.onNewMessage(data);
    this.app.$store.dispatch('addMessage', data);
    this.app.$store.dispatch('updateConversationLastActivity', {
      lastActivityAt,
      conversationId,
    });
  };

  // eslint-disable-next-line class-methods-use-this
  onReload = () => window.location.reload();

  onStatusChange = data => {
    this.app.$store.dispatch('updateConversation', data);
    this.fetchConversationStats();
  };

  onConversationUpdated = data => {
    this.app.$store.dispatch('updateConversation', data);
    this.fetchConversationStats();
  };

  // ClickUp webhook applied a change to a Ticket. `notify` differentiates
  // the loud transitions (Resolvido / Restrição / Encerrado + new resposta)
  // from routine ones — on notify=true we fire a toast. Snackbar resolves
  // the i18n key when action.usei18n is set (see SnackbarContainer.vue).
  onTicketUpdated = data => {
    const { ticket, notify } = data || {};
    if (!ticket) return;
    this.app.$store.dispatch('tickets/updateFromWebsocket', { ticket, notify });
    if (notify) {
      emitter.emit(BUS_EVENTS.SHOW_TOAST, {
        message: 'MEUS_TICKETS.NOTIFICATIONS.STATUS_CHANGED',
        action: { usei18n: true },
      });
    }
  };

  // Meta approved / rejected / paused / disabled a template. Fires an
  // account-wide toast so operators see the transition without having to
  // reload the templates page. The backend already patched the cached
  // status (Fatia 4c); this only surfaces the change to any open UI.
  // eslint-disable-next-line class-methods-use-this
  onMetaTemplateStatusUpdated = data => {
    if (!data?.template_name || !data?.new_status) return;
    emitter.emit(BUS_EVENTS.SHOW_TOAST, {
      message: 'META_TEMPLATES.NOTIFICATIONS.STATUS_CHANGED',
      action: {
        usei18n: true,
        i18nParams: {
          name: data.template_name,
          status: data.new_status,
        },
      },
    });
  };

  // A flow started, moved, waits or ended in a conversation. The store keeps
  // the summary for the header badge / reply-box warning; the open "Fluxo"
  // panel listens to the bus event and refetches the full history.
  onFlowExecutionUpdated = data => {
    // The dashboard keys conversations by display_id.
    const conversationId = data.display_id ?? data.id;
    this.app.$store.dispatch('updateConversationFlowExecution', {
      conversationId,
      flowExecution: data.flow_execution,
    });
    emitter.emit(BUS_EVENTS.FLOW_EXECUTION_UPDATED, { conversationId });
  };

  // The flow editor's AI assistant answered (Flows::AssistantJob).
  // eslint-disable-next-line class-methods-use-this
  onFlowAssistantReply = data => {
    emitter.emit(BUS_EVENTS.FLOW_ASSISTANT_REPLY, data);
  };

  onScheduledMessageCreated = data => {
    this.app.$store.dispatch('handleScheduledMessageCreated', data);
  };

  onScheduledMessageUpdated = data => {
    this.app.$store.dispatch('handleScheduledMessageUpdated', data);
  };

  onScheduledMessageDeleted = data => {
    this.app.$store.dispatch('handleScheduledMessageDeleted', data);
  };

  onRecurringScheduledMessageCreated = data => {
    this.app.$store.dispatch('handleRecurringScheduledMessageCreated', data);
  };

  onRecurringScheduledMessageUpdated = data => {
    this.app.$store.dispatch('handleRecurringScheduledMessageUpdated', data);
  };

  onRecurringScheduledMessageDeleted = data => {
    this.app.$store.dispatch('handleRecurringScheduledMessageDeleted', data);
  };

  onTypingOn = ({ conversation, user }) => {
    const timerKey = `${conversation.id}:${user.type}:${user.id}`;

    this.clearTimer(timerKey);
    this.app.$store.dispatch('conversationTypingStatus/create', {
      conversationId: conversation.id,
      user: { ...user, recording: false },
    });
    this.initTimer({ conversation, user, timerKey });
  };

  onRecording = ({ conversation, user }) => {
    const timerKey = `${conversation.id}:${user.type}:${user.id}`;

    this.clearTimer(timerKey);
    this.app.$store.dispatch('conversationTypingStatus/create', {
      conversationId: conversation.id,
      user: { ...user, recording: true },
    });
    this.initTimer({ conversation, user, timerKey });
  };

  onTypingOff = ({ conversation, user }) => {
    const timerKey = `${conversation.id}:${user.type}:${user.id}`;

    this.clearTimer(timerKey);
    this.app.$store.dispatch('conversationTypingStatus/destroy', {
      conversationId: conversation.id,
      user,
    });
  };

  onConversationMentioned = data => {
    this.app.$store.dispatch('addMentions', data);
    this.app.$store.dispatch('unseenMentions/get');
  };

  clearTimer = timerKey => {
    const timerEvent = this.CancelTyping[timerKey];

    if (timerEvent) {
      clearTimeout(timerEvent);
      this.CancelTyping[timerKey] = null;
    }
  };

  initTimer = ({ conversation, user, timerKey }) => {
    // Turn off typing automatically after 30 seconds
    this.CancelTyping[timerKey] = setTimeout(() => {
      this.onTypingOff({ conversation, user });
    }, 30000);
  };

  // eslint-disable-next-line class-methods-use-this
  fetchConversationStats = () => {
    emitter.emit('fetch_conversation_stats');
  };

  onContactDelete = data => {
    this.app.$store.dispatch(
      'contacts/deleteContactThroughConversations',
      data.id
    );
    this.fetchConversationStats();
  };

  onContactUpdate = data => {
    this.app.$store.dispatch('contacts/updateContact', data);
  };

  onContactGroupSynced = data => {
    this.app.$store.dispatch('groupMembers/setGroupMembers', {
      contactId: data.id,
      members: data.group_members,
      inboxPhoneNumber: data.inbox_phone_number,
      isInboxAdmin: data.is_inbox_admin,
    });
    this.app.$store.dispatch('contacts/updateContact', data);
  };

  onNotificationCreated = data => {
    this.app.$store.dispatch('notifications/addNotification', data);
  };

  onNotificationDeleted = data => {
    this.app.$store.dispatch('notifications/deleteNotification', data);
  };

  onNotificationUpdated = data => {
    this.app.$store.dispatch('notifications/updateNotification', data);
  };

  // Super-admin published a notification with trigger=immediate. The
  // payload only carries the id — we re-fetch /pending so the store
  // also gets the proper visibility-filtered shape (with acknowledgement
  // state) and the modal opens within a second instead of waiting for
  // the 30s polling tick.
  onOperationsNotificationCreated = () => {
    this.app.$store.dispatch('operationsNotifications/fetchPending');
  };

  onCopilotMessageCreated = data => {
    this.app.$store.dispatch('copilotMessages/upsert', data);
  };

  onEnrichmentCompleted = () => {
    this.app.$store.dispatch('accounts/get', { silent: true });
  };

  onInboxProviderConnectionUpdated = data => {
    this.app.$store.dispatch('inboxes/updateProviderConnection', {
      id: data.inbox_id,
      providerConnection: data.provider_connection,
    });
  };

  // The features this member may use changed (an access profile was edited or assigned):
  // ReconnectService reads the user again and leaves what is no longer reachable.
  // eslint-disable-next-line class-methods-use-this
  onFeatureAccessChanged = () => {
    emitter.emit(BUS_EVENTS.FEATURE_ACCESS_CHANGED);
  };

  onCacheInvalidate = data => {
    const keys = data.cache_keys;
    this.app.$store.dispatch('labels/revalidate', { newKey: keys.label });
    this.app.$store.dispatch('inboxes/revalidate', { newKey: keys.inbox });
    this.app.$store.dispatch('teams/revalidate', { newKey: keys.team });
  };

  onInternalChatMessageCreated = data => {
    this.app.$store.dispatch('internalChat/messages/addMessageFromCable', {
      channelId: data.internal_chat_channel_id,
      message: data,
    });
    const channel = this.app.$store.getters['internalChat/getChannelById'](
      data.internal_chat_channel_id
    );
    if (channel) {
      const currentUserId = this.app.$store.getters.getCurrentUser?.id;
      const isOwnMessage = data.sender?.id === currentUserId;
      const activeChannelId =
        this.app.$store.getters['internalChat/getActiveChannelId'];
      const isActiveChannel = activeChannelId === data.internal_chat_channel_id;
      const mentionedIds = data.content_attributes?.mentioned_user_ids || [];
      const isMentioned = mentionedIds.includes(currentUserId);
      this.app.$store.dispatch('internalChat/updateChannel', {
        id: data.internal_chat_channel_id,
        unread_count:
          isActiveChannel || isOwnMessage
            ? channel.unread_count || 0
            : (channel.unread_count || 0) + 1,
        has_unread_mention:
          isActiveChannel || isOwnMessage
            ? false
            : channel.has_unread_mention || isMentioned,
        last_activity_at: data.created_at,
        // The Equipe list of Auris Agents shows the last top-level message.
        ...(data.parent_id
          ? {}
          : {
              last_message: {
                sender_id: data.sender?.id,
                sender_name: data.sender?.name,
                preview: (data.content || '')
                  .replace(/\[@([^\]]*)\]\(mention:[^)]*\)/g, '@$1')
                  .replace(/<[^>]+>/g, '')
                  .slice(0, 80),
                created_at: Math.floor(
                  new Date(data.created_at).getTime() / 1000
                ),
              },
            }),
      });
    }
  };

  // The answer of a Clínica virtual AI teammate is ready (or failed).
  // eslint-disable-next-line class-methods-use-this
  onVirtualClinicMessageUpdated = data => {
    emitter.emit('virtualClinicMessageUpdated', data);
  };

  // A message an Auris Agents teammate wrote on its own (a routine, a task, a
  // channel): the open chat shows it.
  // eslint-disable-next-line class-methods-use-this
  onVirtualClinicMessageCreated = data => {
    emitter.emit('virtualClinicMessageCreated', data);
  };

  // A routine run, background task or hand-off changed (running, done, stopped).
  // eslint-disable-next-line class-methods-use-this
  onVirtualClinicRunUpdated = data => {
    emitter.emit('virtualClinicRunUpdated', data);
  };

  // A message in a room of Auris Agents, new or answered (T16).
  // eslint-disable-next-line class-methods-use-this
  onVirtualClinicRoomMessage = data => {
    emitter.emit('virtualClinicRoomMessage', data);
  };

  // A patient was created, changed or removed (by the team or the AI): the open patient lists reload.
  // eslint-disable-next-line class-methods-use-this
  onPatientUpdated = data => {
    emitter.emit(BUS_EVENTS.PATIENT_UPDATED, data);
  };

  // One AI teammate asking another (the map walks the manager over).
  // eslint-disable-next-line class-methods-use-this
  onVirtualClinicActivity = data => {
    emitter.emit('virtualClinicActivity', data);
  };

  // A step of what the Auris Agents teammates are doing (T01c).
  // eslint-disable-next-line class-methods-use-this
  onAurisAgentsActivity = data => {
    applyActivity(data);
  };

  // The text an AI teammate wrote so far.
  // eslint-disable-next-line class-methods-use-this
  onVirtualClinicMessageDelta = data => {
    emitter.emit('virtualClinicMessageDelta', data);
  };

  onVirtualClinicAlertsUpdated = data => {
    this.app.$store.dispatch('virtualClinic/setAlertCounts', data.counts);
  };

  onInternalChatMessageUpdated = data => {
    this.app.$store.dispatch('internalChat/messages/updateMessageFromCable', {
      channelId: data.internal_chat_channel_id,
      message: data,
    });
  };

  onInternalChatMessageDeleted = data => {
    this.app.$store.dispatch('internalChat/messages/deleteMessageFromCable', {
      channelId: data.internal_chat_channel_id,
      messageId: data.id,
    });
  };

  onInternalChatTypingOn = ({ channel, user }) => {
    this.app.$store.dispatch('internalChatTypingStatus/create', {
      channelId: channel.id,
      user,
    });
  };

  onInternalChatTypingOff = ({ channel, user }) => {
    this.app.$store.dispatch('internalChatTypingStatus/destroy', {
      channelId: channel.id,
      user,
    });
  };

  onInternalChatReactionCreated = data => {
    this.app.$store.dispatch('internalChat/messages/addReactionFromCable', {
      channelId: data.internal_chat_channel_id,
      messageId: data.message_id,
      reaction: data,
    });
  };

  onInternalChatReactionDeleted = data => {
    this.app.$store.dispatch('internalChat/messages/removeReactionFromCable', {
      channelId: data.internal_chat_channel_id,
      messageId: data.message_id,
      reactionId: data.id,
    });
  };

  onInternalChatChannelUpdated = data => {
    const currentUserId = this.app.$store.getters.getCurrentUser?.id;
    const memberIds = data.member_user_ids;

    if (memberIds && currentUserId && data.channel_type === 'private_channel') {
      if (!memberIds.includes(currentUserId)) {
        // Current user was removed from channel
        this.app.$store.commit('internalChat/DELETE_CHANNEL', data.id);
        return;
      }
      // Current user was added: if channel not in store, refetch channels
      const existing = this.app.$store.getters['internalChat/getChannelById'](
        data.id
      );
      if (!existing) {
        this.app.$store.dispatch('internalChat/get');
        return;
      }
    }

    this.app.$store.dispatch('internalChat/updateChannel', data);
  };

  onInternalChatPollVoted = data => {
    this.app.$store.dispatch('internalChat/polls/updatePollFromCable', {
      channelId: data.internal_chat_channel_id,
      poll: data,
    });
  };

  // The server only rings the online agents of the inbox (or the assignee);
  // an agent who set themselves busy/offline in this tab still doesn't ring.
  onVoiceCallIncoming = data => {
    if (data?.provider !== VOICE_CALL_PROVIDERS.WHATSAPP) return;
    const availability = this.app.$store.getters.getCurrentUserAvailability;
    if (availability !== 'online') return;

    useCallsStore().addCall({
      callSid: data.call_id,
      callId: data.id,
      conversationId: data.conversation_id,
      inboxId: data.inbox_id,
      callDirection: VOICE_CALL_DIRECTION.INBOUND,
      provider: VOICE_CALL_PROVIDERS.WHATSAPP,
      sdpOffer: data.sdp_offer,
      iceServers: data.ice_servers,
      caller: data.caller,
    });
  };

  // `connect` is the WebRTC tunnel-ready signal (~20s before pickup on outbound
  // calls): apply the SDP answer, but stay non-active until `outbound_accepted`.
  // applyOutboundAnswer ignores other agents' calls and buffers an answer that
  // arrives before /initiate returned this tab's call id.
  // eslint-disable-next-line class-methods-use-this
  onVoiceCallOutboundConnected = async data => {
    if (data?.provider !== VOICE_CALL_PROVIDERS.WHATSAPP || !data.sdp_answer)
      return;
    try {
      await applyOutboundAnswer(data.id, data.sdp_answer);
    } catch (_) {
      /* noop */
    }
  };

  // The contact picked up (Meta status ACCEPTED): the timer starts.
  // eslint-disable-next-line class-methods-use-this
  onVoiceCallOutboundAccepted = data => {
    if (data?.provider !== VOICE_CALL_PROVIDERS.WHATSAPP) return;
    const store = useCallsStore();
    if (!store.calls.some(c => c.callSid === data.call_id)) return;
    store.setCallActive(data.call_id);
  };

  // Reaches the whole account: only the tab that owns the call tears down WebRTC.
  // eslint-disable-next-line class-methods-use-this
  onVoiceCallEnded = data => {
    if (data?.provider !== VOICE_CALL_PROVIDERS.WHATSAPP) return;
    if (isLocalWhatsappCall(data.id)) cleanupWhatsappSession();
    useCallsStore().removeCall(data.call_id);
  };
}

export default {
  init(store, pubsubToken) {
    return new ActionCableConnector({ $store: store }, pubsubToken);
  },
};
