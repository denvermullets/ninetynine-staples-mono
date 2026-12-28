module DeckBuilder
  # Points a staged row at another source, or at none. new_finish turns all the row's copies into that finish,
  # for using a regular copy where a foil was planned; without it they keep the finishes they have.
  class SwapSource < Service
    def initialize(deck:, collection_magic_card_id:, new_source_collection_id:, new_magic_card_id: nil,
                   new_finish: nil)
      @deck = deck
      @deck_card = deck.collection_magic_cards.staged.find(collection_magic_card_id)
      @new_source_id = new_source_collection_id.presence
      @new_magic_card_id = new_magic_card_id.presence&.to_i
      @magic_card = @deck_card.magic_card
      @new_finish = new_finish.presence&.to_sym
    end

    def call
      return error('Invalid finish') if @new_finish && SourceShortfall::TYPES.exclude?(@new_finish)
      return error('Already using this source') if same_source_and_printing? && quantities == staged

      validation = validate_new_source
      return validation unless validation[:success]

      perform_swap
      success_result
    rescue ActiveRecord::RecordNotFound
      error('Card not found')
    rescue StandardError => e
      error(e.message)
    end

    private

    def error(message)
      { success: false, error: message }
    end

    def same_source_and_printing?
      same_source = @deck_card.source_collection_id == @new_source_id&.to_i
      same_printing = @new_magic_card_id.nil? || @deck_card.magic_card_id == @new_magic_card_id
      same_source && same_printing
    end

    def staged = SourceShortfall.staged_on(@deck_card)

    # the copies the row will hold, by type
    def quantities
      @quantities ||= if @new_finish
                        SourceShortfall::TYPES.index_with(0).merge(@new_finish => staged.values.sum)
                      else
                        staged
                      end
    end

    # Finalize takes the copies out type for type, so the new source has to cover each type
    def validate_new_source
      return { success: true } unless @new_source_id

      source = find_source_card
      return error('Card not found in source collection') unless source

      available = StagedQuantities.calculate_available(source: source, exclude_card_id: @deck_card.id)
      short = SourceShortfall.first(needed: quantities, available: available)
      return error("Only #{short[:available]} #{SourceShortfall::LABELS[short[:type]]} available") if short

      { success: true }
    end

    def find_source_card
      CollectionMagicCard.find_by(
        collection_id: @new_source_id,
        magic_card_id: target_magic_card_id,
        staged: false,
        needed: false
      )
    end

    def target_magic_card_id
      @new_magic_card_id || @magic_card.id
    end

    def perform_swap
      ActiveRecord::Base.transaction do
        updates = { source_collection_id: @new_source_id }
        updates.merge!(quantities.transform_keys(SourceShortfall::STAGED_COLUMNS))
        updates.merge!(printing_updates) if @new_magic_card_id
        @deck_card.update!(updates)
      end
    end

    def printing_updates
      { magic_card_id: @new_magic_card_id, card_uuid: MagicCard.find(@new_magic_card_id).card_uuid }
    end

    def success_result
      source_name = @new_source_id ? Collection.find(@new_source_id).name : 'planned'
      { success: true, card_name: @deck_card.magic_card.name, source_name: source_name }
    end
  end
end
