module DeckBuilder
  # Where a staged row's copies could come from, one entry per printing, collection and finish. A finish
  # other than the row's own is offered too, since the swap changes the row to match. Those come last.
  class FindAvailableSources < Service
    def initialize(card:, user:, deck:)
      @card = card
      @user = user
      @deck = deck
      @needed = SourceShortfall.staged_on(card)
    end

    def call
      user_copies.flat_map { |cmc| source_results(cmc) }
                 .partition { |source| as_staged?(source[:finish]) }.flatten
    end

    private

    def user_copies
      CollectionMagicCard
        .joins(:collection, :magic_card)
        .includes(:collection, magic_card: :boxset)
        .where(collections: { user_id: @user.id })
        .where(magic_card_id: printing_ids, staged: false, needed: false)
        .where.not(collection_id: @deck.id)
    end

    def printing_ids
      @printing_ids ||= MagicCard.where(scryfall_oracle_id: oracle_id).pluck(:id)
    end

    def oracle_id
      @card.magic_card.scryfall_oracle_id
    end

    # Every finish that covers all the row's copies by itself. A row of mixed finishes can also be covered as
    # it is, type for type, which is the entry with no finish.
    def source_results(cmc)
      available = StagedQuantities.calculate_available(source: cmc, exclude_card_id: @card.id)
      total = @needed.values.sum

      finishes = SourceShortfall::TYPES.select { |type| available[type].positive? && available[type] >= total }
      finishes.unshift(nil) if mixed? && !SourceShortfall.first(needed: @needed, available: available)
      finishes.map { |finish| build_source_result(cmc, finish, available) }
    end

    def build_source_result(cmc, finish, available)
      {
        collection_id: cmc.collection_id,
        collection_name: cmc.collection.name,
        in_deck: Collection.deck_type?(cmc.collection.collection_type),
        magic_card: cmc.magic_card,
        finish: finish,
        available: available.slice(*(finish ? [finish] : held_types)),
        is_current: current_source?(cmc) && as_staged?(finish)
      }
    end

    # the row's own finishes, so picking it changes no finish
    def as_staged?(finish) = finish.nil? || held_types == [finish]

    def held_types = @needed.select { |_type, count| count.positive? }.keys

    def mixed? = held_types.many?

    def current_source?(cmc)
      cmc.collection_id == @card.source_collection_id && cmc.magic_card_id == @card.magic_card_id
    end
  end
end
