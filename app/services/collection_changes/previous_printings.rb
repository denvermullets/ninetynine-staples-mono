# Finds the card each printing swap in a page of changes moved away from, and sets it as previous_card.
# The change only links the printing it ended on: the one before is a "SET #number" label, which together
# with the name is enough to look it up. Left nil when it is no longer in the catalog.
module CollectionChanges
  class PreviousPrintings < Service
    def initialize(changes:)
      @swaps = changes.select(&:printing_swap?)
    end

    def call
      return if @swaps.empty?

      cards = candidates.index_by { |card| [card.name, card.boxset.code, card.card_number] }
      @swaps.each { |change| change.previous_card = cards[[change.card_name, *code_and_number(change)]] }
    end

    private

    # every pairing of the names, sets and numbers involved, in one query
    def candidates
      codes, numbers = @swaps.map { |change| code_and_number(change) }.transpose
      MagicCard.joins(:boxset).preload(:boxset)
               .where(name: @swaps.map(&:card_name), card_number: numbers, card_side: [nil, 'a'])
               .where(boxsets: { code: codes })
    end

    def code_and_number(change)
      change.details['printing'].first.to_s.split(' #', 2).values_at(0, 1)
    end
  end
end
