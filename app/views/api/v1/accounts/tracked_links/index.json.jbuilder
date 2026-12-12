json.payload do
  json.array! @links do |link|
    json.partial! 'tracked_link', link: link,
                                  clicks_count: @clicks_count[link.id] || 0,
                                  conversations_count: @conversations_count[link.source_id] || 0
  end
end
