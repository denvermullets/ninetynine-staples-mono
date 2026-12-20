# For the rows that make up a deck: changing one clears the bracket saved on its deck.
module ResetsDeckBracket
  extend ActiveSupport::Concern

  included do
    after_save { clear_deck_bracket if saved_changes? }
    after_destroy :clear_deck_bracket
  end

  private

  # both decks, when the row moved from one to another
  def clear_deck_bracket
    Collection.where(id: [collection_id, collection_id_before_last_save].compact).clear_detected_brackets
  end
end
