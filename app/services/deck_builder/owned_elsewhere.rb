module DeckBuilder
  # The oracle ids of the cards a user has a copy of outside this deck, as a subquery. A binder or another
  # deck, any printing, any finish: it says the card is around, not that a copy is free to use here.
  class OwnedElsewhere < Service
    def initialize(deck:, user:)
      @deck = deck
      @user = user
    end

    def call
      MagicCard.where(id: owned_rows.select(:magic_card_id)).where.not(scryfall_oracle_id: nil)
               .select(:scryfall_oracle_id)
    end

    private

    def owned_rows
      CollectionMagicCard.finalized.owned
                         .where(collection_id: @user.collections.where.not(id: @deck.id).select(:id))
                         .where("#{CollectionMagicCard::PLAYABLE_QUANTITY_SQL} > 0")
    end
  end
end
