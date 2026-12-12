json.partial! 'tracked_link', link: @link,
                              clicks_count: @link.clicks.count,
                              conversations_count: @link.account.conversations.where(
                                "additional_attributes -> 'campaign_referral' ->> 'source_id' = ?", @link.source_id
                              ).count
