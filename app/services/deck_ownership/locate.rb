# Where a user's copies of some cards physically are: free in a collection, or in one of their decks.
#
# Any printing counts, and so does a proxy - it is a card on hand. A copy staged out of a binder for a
# deck is still in the binder until that deck is finalized, but it is spoken for, so it is counted as in
# the deck. Digital decks never hold owned rows, so they never show up here.
module DeckOwnership
  class Locate < Service
    def initialize(user:, oracle_ids:)
      @user = user
      @oracle_ids = oracle_ids
    end

    # -> { oracle_id => { free: [Location], in_decks: [Location] } }, cards with no copies left out
    def call
      rows = owned_rows.to_a
      return {} if rows.empty?

      @available = DeckBuilder::StagedQuantities.calculate_available_batch(sources: rows)
      @staged = staged_rows(rows).group_by { |row| [row.source_collection_id, row.magic_card_id] }

      rows.group_by { |row| row.magic_card.scryfall_oracle_id }.transform_values { |copies| split(copies) }
    end

    private

    def owned_rows
      @user.collection_magic_cards.finalized.owned
           .joins(:magic_card).includes(:collection, :magic_card)
           .where(magic_cards: { scryfall_oracle_id: @oracle_ids })
           .order(:id)
    end

    def staged_rows(sources)
      CollectionMagicCard.staged.includes(:collection)
                         .where(source_collection_id: sources.map(&:collection_id).uniq,
                                magic_card_id: sources.map(&:magic_card_id).uniq)
                         .order(:id)
    end

    def split(copies)
      in_decks, free = copies.partition { |row| Collection.deck_type?(row.collection.collection_type) }

      { free: merge(free.map { |row| unstaged(row) }),
        in_decks: merge(in_decks.map { |row| unstaged(row) } + copies.flat_map { |row| staged_from(row) }) }
    end

    def unstaged(row)
      location(row.collection, @available[row.id])
    end

    # The decks holding this row's staged copies. More can be staged than the row still has, so what is
    # handed out stops, finish by finish, at the copies that exist. The staged rows are taken out of the
    # hash because a second row for the same printing in the same collection would count them again.
    def staged_from(row)
      left = DeckBuilder::SourceShortfall.held_by(row).merge(@available[row.id]) { |_type, held, free| held - free }

      (@staged.delete([row.collection_id, row.magic_card_id]) || []).map do |staged|
        taken = DeckBuilder::SourceShortfall.staged_on(staged).to_h { |type, count| [type, [count, left[type]].min] }
        left = left.merge(taken) { |_type, before, now| before - now }
        location(staged.collection, taken)
      end
    end

    def location(collection, counts)
      Location.new(collection_id: collection.id, name: collection.name, quantity: counts.values.sum,
                   proxies: counts[:proxy] + counts[:proxy_foil])
    end

    # one entry per collection, however many printings it has
    def merge(locations)
      locations.select { |entry| entry.quantity.positive? }.group_by(&:collection_id).map do |_id, entries|
        entries.first.with(quantity: entries.sum(&:quantity), proxies: entries.sum(&:proxies))
      end
    end
  end
end
