module DeckOwnershipsHelper
  TAB_LABELS = { available: 'Available', in_decks: 'In other decks', missing: 'Missing' }.freeze
  EMPTY_MESSAGES = {
    available: 'None of this deck is free in your collection.',
    in_decks: 'None of this deck is in your other decks.',
    missing: 'Nothing to get for this deck.'
  }.freeze

  def deck_ownership_tab_label(tab) = TAB_LABELS.fetch(tab)
  def deck_ownership_empty_message(tab) = EMPTY_MESSAGES.fetch(tab)
end
