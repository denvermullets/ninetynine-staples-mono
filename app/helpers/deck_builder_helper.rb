module DeckBuilderHelper
  def finalize_confirm_message(staged_count)
    moves = case staged_count
            when 0 then 'There are no staged cards to move.'
            when 1 then 'This moves 1 staged card out of its source collection and into this deck.'
            else "This moves #{staged_count} staged cards out of their source collections and into this deck."
            end
    "#{moves} Planned cards aren't affected — they stay planned until you own them. Continue?"
  end

  # One entry per finish for the edit quantity modal. A finish the printing doesn't come in is only offered
  # when the row already holds some, so it can still be taken off; proxies can be made of anything
  def quantity_fields(card)
    held = card.display_quantity_breakdown
    offered = { regular: card.magic_card.non_foil_available?, foil: card.magic_card.foil_available? }
    offered = {} if offered.values.none? # no finish data for this printing
    labels = { regular: 'Regular', foil: 'Foil', proxy: 'Proxy Regular', proxy_foil: 'Proxy Foil' }

    labels.map do |type, label|
      { type: type, label: label, name: DeckBuilder::UpdateQuantity::OWNED_COLUMNS[type],
        current: held.fetch(type, 0), offered: held.key?(type) || offered.fetch(type, true),
        autofocus: type == (held.keys.first || :regular) }
    end
  end
end
