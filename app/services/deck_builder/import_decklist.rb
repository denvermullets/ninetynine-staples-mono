module DeckBuilder
  # Adds a whole pasted decklist to a digital deck in one go. The other decks go through the bulk import page
  # a card at a time, because each card may come out of a collection; here there is nothing to choose.
  #
  # A line names a card rather than a printing (see Decklist::Parse), so each gets Decklist::DefaultPrintings'
  # pick. Maybeboard and token lines are not part of the deck and are left out. Whatever could not be matched
  # comes back in `unmatched` as lines that can be fixed and pasted again.
  class ImportDecklist < Service
    MAX_LENGTH = 100_000
    IGNORED_BOARDS = %w[maybeboard tokens].freeze
    MAX_COMMANDERS = 2

    class Failed < StandardError; end

    def initialize(deck:, text:)
      @deck = deck
      @text = text.to_s
    end

    def call
      error = validation_error
      return { success: false, error: error } if error

      resolved = Decklist::Resolve.call(entries: entries)
      printings = Decklist::DefaultPrintings.call(oracle_ids: resolved[:resolved].pluck(:oracle_id).uniq,
                                                  preload: :finishes)
      matched, unprinted = resolved[:resolved].partition { |entry| printings.key?(entry[:oracle_id]) }
      add_cards(matched, printings)

      { success: true, added: matched.sum { |entry| entry[:quantity] },
        unmatched: lines(resolved[:ambiguous] + resolved[:unresolved] + unprinted) }
    rescue ActiveRecord::RecordInvalid, Failed => e
      { success: false, error: e.message }
    end

    private

    def validation_error
      return 'Only digital decks can import a whole list' unless @deck.digital_deck?
      return 'That list is too long' if @text.length > MAX_LENGTH
      return 'Paste a decklist first' if entries.empty?

      "Paste at most #{Decklist::Parse::MAX_CARDS} different cards" if entries.size > Decklist::Parse::MAX_CARDS
    end

    def entries
      @entries ||= Decklist::Parse.call(text: @text).reject { |_, entry| IGNORED_BOARDS.include?(entry[:board]) }
    end

    def add_cards(matched, printings)
      ActiveRecord::Base.transaction do
        ChangeLog.track(reason: 'decklist') do
          matched.each { |entry| add_card(entry, printings[entry[:oracle_id]]) }
        end
      end
    end

    def add_card(entry, printing)
      result = AddCard.call(deck: @deck, magic_card_id: printing.id, card_type: finish(printing),
                            quantity: entry[:quantity])
      # AddCard reports failure rather than raising, so raise here or half a list would be kept
      raise Failed, result[:error] unless result[:success]

      board = board_for(entry, printing)
      result[:card].update!(board_type: board) if board
    end

    def finish(printing)
      printing.foil_available? && !printing.non_foil_available? ? 'foil' : 'regular'
    end

    # nil leaves the row on the mainboard, or on the board it was already on
    def board_for(entry, printing)
      return 'sideboard' if entry[:board] == 'sideboard'

      return unless entry[:board] == 'commander' && printing.can_be_commander

      'commander' if @deck.commanders.count < MAX_COMMANDERS
    end

    def lines(entries)
      entries.map { |entry| "#{entry[:quantity]} #{entry[:name]}" }
    end
  end
end
