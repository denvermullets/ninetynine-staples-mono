# Compares two states of a collection_magic_cards row, as attribute hashes, for the change log. Either can
# be nil: the row did not exist. A row holding no copies counts as not existing, because the deck builder
# creates one empty and then fills it.
#
# `details` only has the keys that changed, each a [before, after] pair:
#   copies   - { finish => pair }
#   status   - staged, needed or owned; before is nil on a new card, and a new owned card has no status
#   board    - before is nil on a new card, and a new mainboard card has no board
#   printing - "SET #number"
#   source   - the collection a staged card will come from, nil when it is only planned
#   trade    - { finish => pair }, copies marked for trade
module CollectionChanges
  class CardDiff
    FINISHES = { 'regular' => 'quantity', 'foil' => 'foil_quantity',
                 'proxy' => 'proxy_quantity', 'proxy_foil' => 'proxy_foil_quantity' }.freeze
    TRADE_FINISHES = { 'regular' => 'trade_quantity', 'foil' => 'trade_foil_quantity' }.freeze

    def initialize(before, after)
      @before = before if copies(before).values.any?(&:positive?)
      @after = after if copies(after).values.any?(&:positive?)
    end

    def action
      return if @before.nil? && @after.nil?
      return 'added' if @before.nil?
      return 'removed' if @after.nil?

      'changed' if details.any?
    end

    def details
      @details ||= { 'copies' => pairs(copies(@before), copies(@after)), 'status' => status_change,
                     'board' => board_change, **edits }.compact_blank
    end

    private

    # what only a row that was there before and after can have changed
    def edits
      return {} unless @before && @after

      { 'printing' => printing_change, 'source' => source_change, 'trade' => trade_change }
    end

    # a staged row holds its copies in the staged_* columns until it is finalized
    def copies(row)
      prefix = 'staged_' if row && row['staged']
      FINISHES.transform_values { |column| row ? row["#{prefix}#{column}"].to_i : 0 }
    end

    def pairs(before, after)
      before.to_h { |key, value| [key, [value, after[key]]] }.reject { |_, (from, to)| from == to }
    end

    def status(row)
      return 'staged' if row['staged']

      row['needed'] ? 'needed' : 'owned'
    end

    def status_change
      change_of('owned') { |row| status(row) }
    end

    def board_change
      change_of('mainboard') { |row| row['board_type'] || 'mainboard' }
    end

    # `default` goes without saying on a card that has just been added
    def change_of(default)
      return unless @after

      from = @before && yield(@before)
      to = yield(@after)
      [from, to] unless to == (from || default)
    end

    def printing_change
      ids = [@before, @after].pluck('magic_card_id')
      return if ids.first == ids.last

      cards = MagicCard.includes(:boxset).where(id: ids).index_by(&:id)
      ids.map { |id| printing_label(cards[id]) }
    end

    def printing_label(card)
      "#{card.boxset&.code} ##{card.card_number}" if card
    end

    # finalizing clears the source too, but that is the status change's to tell
    def source_change
      ids = [@before, @after].pluck('source_collection_id')
      return if ids.first == ids.last || status(@after) != 'staged'

      names = Collection.where(id: ids.compact).pluck(:id, :name).to_h
      ids.map { |id| names[id] }
    end

    # copies leaving a row take their trade marks with them, which is not a change of its own
    def trade_change
      return if copies(@before) != copies(@after)

      pairs(*[@before, @after].map { |row| TRADE_FINISHES.transform_values { |column| row[column].to_i } })
    end
  end
end
