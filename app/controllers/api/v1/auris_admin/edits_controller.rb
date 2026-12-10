# The MCP Auris admin write endpoints: one account per call, a dry run unless
# `dry_run: false` is sent, answering with the before → after of each changed
# field and logging it on a `[SuperAdminMcp]` line. A save goes through the
# models, so it keeps the Super Admin form rules and is recorded in the
# account's ActivityLog with source `api` and the super admin as the actor.
# Personal access token only: the MCP OAuth token is refused on anything but GET.
class Api::V1::AurisAdmin::EditsController < Api::V1::AurisAdmin::BaseController
  private

  def dry_run?
    ActiveModel::Type::Boolean.new.cast(params[:dry_run]) != false
  end

  def render_errors(errors)
    render json: { errors: errors }, status: :unprocessable_entity
  end

  def render_changes(subject, changes, **extra)
    Rails.logger.info("[SuperAdminMcp] user=#{Current.user.id} dry_run=#{dry_run?} #{action_name} #{subject} changes=#{changes.to_json}")
    render json: { dry_run: dry_run?, **extra, changes: changes }
  end

  def changed_keys(before, after)
    before ||= {}
    after ||= {}
    (before.keys | after.keys).each_with_object({}) do |key, changes|
      changes[key] = [before[key], after[key]] unless before[key] == after[key]
    end
  end
end
