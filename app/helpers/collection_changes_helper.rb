# Wording for a collection's change log.
module CollectionChangesHelper
  CHANGE_LABELS = { 'added' => 'Added', 'removed' => 'Removed', 'changed' => 'Changed', 'created' => 'Created',
                    'edited' => 'Edited', 'tagged' => 'Tagged', 'untagged' => 'Untagged' }.freeze
  CHANGE_COLORS = { 'added' => 'text-accent-50', 'removed' => 'text-accent-100' }.freeze
  EDIT_LABELS = { 'collection_type' => 'type', 'bracket_level' => 'bracket' }.freeze

  def change_label(change)
    return 'Swapped' if change.printing_swap?

    CHANGE_LABELS.fetch(change.action)
  end

  def change_color(change)
    CHANGE_COLORS.fetch(change.action, 'text-grey-text')
  end

  def change_subject(change)
    return change.card_name if change.card?

    change.details['tag'] || change.collection.name
  end

  # what happened, a phrase at a time: ["+2 regular", "staged", "from Trade Binder"]
  def change_phrases(change)
    return edit_phrases(change.details) unless change.card?

    details = change.details
    [*copies_phrases(details['copies']), status_phrase(change), board_phrase(details['board']),
     source_phrase(details['source']), *trade_phrases(details['trade']),
     related_phrase(change)].compact
  end

  # shows the card's image while the pointer is over the element these are on
  def card_hover_data(card)
    image = card&.image_large || card&.image_medium
    return {} if image.blank?

    { controller: 'card-hover', card_hover_image_value: image, card_hover_name_value: card.name,
      action: 'mouseenter->card-hover#show mouseleave->card-hover#hide mousemove->card-hover#move' }
  end

  # the heading over an entry with more than one change
  def change_entry_title(entry)
    first = entry.changes.first
    case first.reason
    when 'import' then 'Imported from CSV'
    when 'decklist' then 'Imported a decklist'
    when 'precon' then 'Imported a precon'
    when 'merge' then "Merged in #{first.related_name}"
    when 'finalize' then first.details.key?('status') ? 'Finalized' : "Moved to #{first.related_name}"
    else 'Several changes'
    end
  end

  def change_log_back_path(collection)
    return deck_builder_path(collection) if Collection.deck_type?(collection.collection_type)

    collection_show_path(collection.user.username, collection.id)
  end

  private

  def copies_phrases(copies)
    copies.to_h.map do |finish, (before, after)|
      "#{after > before ? '+' : '−'}#{(after - before).abs} #{finish.tr('_', ' ')}"
    end
  end

  # every card in a digital deck is staged, so saying so would only be noise
  def status_phrase(change)
    status = change.details['status']
    return if status.nil? || change.collection.digital_deck?

    before, after = status
    return after if before.nil?

    before == 'staged' && after == 'owned' ? 'finalized' : "#{before} → #{after}"
  end

  def board_phrase(board)
    return unless board

    board.last == 'commander' ? 'set as commander' : "moved to #{board.last}"
  end

  def source_phrase(source)
    "source #{arrow_phrase(source.map { |name| name || 'planned' })}" if source
  end

  def trade_phrases(trade)
    trade.to_h.map { |finish, (before, after)| "#{finish} copies for trade #{before} → #{after}" }
  end

  def arrow_phrase(pair)
    pair&.join(' → ')
  end

  def related_phrase(change)
    return if change.related_name.blank?

    net = change.details['copies'].to_h.values.sum { |before, after| after - before }
    direction = net.negative? ? 'to' : 'from'
    related = change.related_collection
    name = change.related_name
    if related
      name = link_to(related.name, change_log_back_path(related), class: 'hover:text-accent-50',
                                                                  data: { turbo_frame: '_top' })
    end
    safe_join([direction, ' ', name])
  end

  # a description can run to paragraphs, so the log only says that it changed
  def edit_phrases(details)
    details.except('tag').map do |column, (before, after)|
      next 'description updated' if column == 'description'

      "#{EDIT_LABELS.fetch(column, column)} #{edit_value(column, before)} → #{edit_value(column, after)}"
    end
  end

  def edit_value(column, value)
    return 'none' if value.blank?

    column == 'collection_type' ? value.humanize.downcase : value
  end
end
