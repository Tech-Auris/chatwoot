# Account setup for super admins (the Auris team), served under
# /api/v1/super_admin for the MCP Auris admin tools, across every account,
# whether or not the super admin is a member of it. Reads work with the
# personal access token and with the MCP OAuth token; the OAuth token is
# refused on anything but GET (AccessTokenAuthHelper), so edits need the
# personal access token. A restricted super admin (financial, commercial,
# legal) is refused: the AI setup belongs to the full console.
class Api::V1::AurisAdmin::BaseController < Api::BaseController
  before_action :ensure_super_admin

  private

  def ensure_super_admin
    return if Current.user.is_a?(::SuperAdmin) && !Current.user.restricted?

    render json: { error: 'Only super admins can read this' }, status: :forbidden
  end
end
