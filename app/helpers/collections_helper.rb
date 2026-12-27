module CollectionsHelper
  def destroy_collection_message(collection)
    if collection.digital_deck?
      "Are you sure? This permanently deletes \"#{collection.name}\" and its " \
        "#{pluralize(collection.listed_card_count, 'card')}. Your collection isn't affected. This cannot be undone."
    else
      "Are you sure? This permanently deletes \"#{collection.name}\" and removes its " \
        "#{collection.total_cards} cards (#{number_to_currency(collection.total_value || 0)}) from your collection. " \
        'This cannot be undone.'
    end
  end
end
