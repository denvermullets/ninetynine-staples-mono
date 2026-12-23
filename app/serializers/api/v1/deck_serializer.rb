# A deck with its whole decklist, as the client loads it to play. `deck` is the same summary the index
# returns; `cards` has one entry per card and board, so two rows of the same printing on one board (an
# owned copy beside a staged one) come out as one entry with their copies added up. The entry has a `finish`
# (Api::V1::CardFinish) when any of those copies is foil.
class Api::V1::DeckSerializer
  BOARD_ORDER = %w[commander mainboard sideboard].freeze

  def initialize(deck, rulings: false)
    @deck = deck
    @rulings = rulings
  end

  def as_json(*)
    entries = decklist_entries
    cards = card_payloads(entries.map(&:first))

    {
      deck: Api::V1::DeckSummarySerializer.many([@deck]).first,
      cards: entries.map do |card, board, quantity, foil|
        { board: board, quantity: quantity, finish: Api::V1::CardFinish.for(card, foil: foil),
          card: cards[card.id] }.compact
      end,
      # reserved for the tokens a deck makes; nothing fills it yet
      tokens: []
    }
  end

  private

  # [[MagicCard, board, quantity, foil?]], commander first, then in the order the rows were added
  def decklist_entries
    rows = @deck.collection_magic_cards.includes(magic_card: Api::V1::CardFinish::PRELOADS).order(:id)

    rows.group_by { |row| [row.magic_card_id, row.board_type || 'mainboard'] }
        .map { |(_, board), group| merged_entry(board, group) }
        .select { |_, _, quantity, _| quantity.positive? }
        .sort_by.with_index { |(_, board), index| [board_rank(board), index] }
  end

  def merged_entry(board, rows)
    [rows.first.magic_card, board, rows.sum(&:decklist_quantity), rows.any?(&:decklist_foil?)]
  end

  def board_rank(board)
    BOARD_ORDER.index(board) || BOARD_ORDER.length
  end

  # { magic_card_id => card JSON }, each printing serialized once even when it sits on two boards
  def card_payloads(cards)
    cards = cards.uniq
    cards.map(&:id).zip(Api::V1::CardSerializer.many(cards, rulings: @rulings)).to_h
  end
end
