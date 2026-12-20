module DeckBuilder
  # Sets how many copies of each finish a deck row holds. All zero removes the row. On a finalized row these
  # are owned copies, so this corrects the count the way a collection's Adjust does: nothing moves to or
  # from another collection, which is what a transfer is for.
  class UpdateQuantity < Service
    OWNED_COLUMNS = {
      regular: :quantity, foil: :foil_quantity, proxy: :proxy_quantity, proxy_foil: :proxy_foil_quantity
    }.freeze

    def initialize(deck:, card_id:, quantities:)
      @deck = deck
      @card_id = card_id
      @quantities = SourceShortfall::TYPES.index_with { |type| quantities[type].to_i }
    end

    def call
      @card = @deck.collection_magic_cards.find(@card_id)

      error = validation_error
      return { success: false, error: error } if error
      return remove_card if @quantities.values.all?(&:zero?)

      update_card
      { success: true, card_name: @card.magic_card.name }
    rescue ActiveRecord::RecordNotFound
      { success: false, error: 'Card not found' }
    end

    private

    def update_card
      columns = @card.staged? ? SourceShortfall::STAGED_COLUMNS : OWNED_COLUMNS

      ActiveRecord::Base.transaction do
        @card.update!(@quantities.transform_keys(columns))
        Collections::UpdateTotals.call(collection: @deck) unless @card.staged? || @card.needed?
      end
    end

    def validation_error
      return 'Quantities cannot be negative' if @quantities.values.any?(&:negative?)

      source_error if @card.from_owned_collection?
    end

    # proxies are their own type on a staged row - Finalize won't cover a regular copy with a proxy
    def source_error
      return if @quantities.values.all?(&:zero?)

      available = CalculateEditAvailability.call(card: @card)
      return 'Source collection card not found' if available.empty?

      short = SourceShortfall.first(needed: @quantities, available: available)
      "Only #{short[:available]} #{SourceShortfall::LABELS[short[:type]]} available" if short
    end

    # by row, not by card: the deck can hold a finalized row of the same printing that has to stay
    def remove_card
      DeleteCard.call(deck: @deck, collection_magic_card_id: @card.id)
                .merge(card_name: @card.magic_card.name, removed: true)
    end
  end
end
