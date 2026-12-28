module DeckBuilder
  # The next planned card its owner has a copy of somewhere else, for going through a deck one card at a
  # time. Any printing or finish counts as having it: whether a copy can be used is up to the source modal.
  class NextToSource < Service
    # after: the row just dealt with, picked or skipped. Rows go in id order, so none comes up twice
    def initialize(deck:, user:, after: nil)
      @deck = deck
      @user = user
      @after = after.to_i
    end

    def call
      @deck.collection_magic_cards.planned.joins(:magic_card)
           .where('collection_magic_cards.id > ?', @after)
           .where(magic_cards: { scryfall_oracle_id: OwnedElsewhere.call(deck: @deck, user: @user) })
           .order(:id).first
    end
  end
end
