json.payload do
  json.array! @access_profiles do |access_profile|
    json.partial! 'api/v1/accounts/access_profiles/access_profile', access_profile: access_profile,
                                                                    members_count: @member_counts[access_profile.id].to_i
  end
end
