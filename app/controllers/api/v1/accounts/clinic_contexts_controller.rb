# The clinic context the secretary AI reads (Clinic::ContextSerializer), fetched by n8n with the
# AI user's access token when the account is migrated (`internal_onboarding_migrated`) and again
# after each `clinic_context.updated` webhook. Answers 304 when the If-None-Match ETag still matches.
# An account still on the Dashboard has no clinic context here: 404, so n8n keeps reading Supabase.
class Api::V1::Accounts::ClinicContextsController < Api::V1::Accounts::BaseController
  def show
    return render json: { error: 'The clinic context is only available for accounts migrated off the Dashboard' }, status: :not_found unless
      Current.account.internal_onboarding_migrated?

    body = Clinic::ContextSerializer.new(Current.account).as_json.to_json
    render json: body if stale?(etag: Digest::SHA256.hexdigest(body), public: false)
  end
end
