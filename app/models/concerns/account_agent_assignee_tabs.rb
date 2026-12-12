# Super Admin toggles that keep basic agents (role `agent`, no custom role) off
# the conversation queue: they hide the "Unassigned" and "All" tabs. Hiding
# "Unassigned" hides "All" too, since "All" would still list every unassigned
# conversation. Kept in `settings` because `config/features.yml` is full.
#
# They are the defaults of the `conversations.view_unassigned` and
# `conversations.view_others` capabilities for agents without an access profile
# (FeatureAccess), applied to lists, links, search and realtime events by
# Conversations::Visibility.
module AccountAgentAssigneeTabs
  extend ActiveSupport::Concern

  included do
    store_accessor :settings, :hide_agent_unassigned_tab, :hide_agent_all_tab

    before_validation :enforce_agent_assignee_tabs_constraint
  end

  def hides_agent_assignee_tabs?
    hide_agent_unassigned_tab || hide_agent_all_tab
  end

  private

  def enforce_agent_assignee_tabs_constraint
    self.hide_agent_all_tab = true if hide_agent_unassigned_tab
  end
end
