class MetaTemplatePolicy < ApplicationPolicy
  # Read: any agent-or-above can browse the template catalog. The sidebar
  # gate keeps the menu hidden for accounts without a Cloud WhatsApp
  # inbox, so agents on Baileys-only accounts never see this at all.
  def index?
    @account_user.administrator? || @account_user.manager? || @account_user.agent?
  end

  def show?
    index?
  end

  # Trigger an on-demand refresh from Meta. Same read audience — the sync
  # itself is a stateless refresh of `channel.message_templates`, not a
  # mutation of any user data.
  def sync?
    index?
  end

  # Same read audience as `index?`: analytics only exposes counts derived
  # from the account's own outgoing messages — nothing an agent could not
  # already reach through the reports pages.
  def analytics?
    index?
  end

  # The same counts for every template of the inbox at once.
  def inbox_analytics?
    index?
  end

  # The Auris kit catalog with this inbox's clinic data and template status.
  def kit?
    index?
  end

  # Reserved for the follow-up slices (Fatia 3+). Managers and
  # administrators can create/edit/delete; agents cannot.
  def create?
    @account_user.administrator? || @account_user.manager?
  end

  def update?
    create?
  end

  # Installs the kit's missing follow-up templates on the WABA.
  def install_follow_up?
    create?
  end

  def destroy?
    create?
  end

  # Uploading header media is part of the create/edit workflow — same
  # audience. Blocking agents keeps operators from burning our proxy on
  # arbitrary file uploads.
  def upload_header_media?
    create?
  end
end
