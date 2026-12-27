module DeckRules
  # -> { deck_combo_id => Bracket }, for the unfinished combos that would move the deck to a higher bracket
  # than the one it is detected at now. Each is judged on its own, by the rules DetectBracket uses, as if its
  # missing cards were in the deck. Commander decks only, digital ones included.
  class ComboBrackets < Service
    def initialize(deck:, deck_combos:)
      @deck = deck
      @deck_combos = deck_combos.select { |deck_combo| deck_combo.combo_type == 'almost_included' }
    end

    def call
      return {} if @deck_combos.empty? || !@deck.commander_format?

      current = detect
      return {} unless current

      @deck_combos.to_h { |deck_combo| [deck_combo.id, detect(deck_combo)] }
                  .select { |_, bracket| bracket && bracket.level > current.level }
    end

    private

    def detect(added = nil)
      DetectBracket.call(deck: @deck, brackets: brackets, context: context(added))[:detected_bracket]
    end

    # a new hash each time: the evaluators keep their working in it
    def context(added)
      combos = infinite_combos
      game_changers = deck_game_changers
      if added
        combos += [added] if added.combo.infinite?
        game_changers |= missing_game_changers.values_at(*added.deck_combo_missing_cards.map(&:oracle_id)).compact
      end
      { infinite_combos: combos, deck_game_changers: game_changers }
    end

    def brackets = @brackets ||= Bracket.enabled.ordered.includes(:deck_rules).to_a

    def infinite_combos = @infinite_combos ||= @deck.deck_combos.included_infinite.to_a

    def deck_game_changers
      @deck_game_changers ||= begin
        rows = @deck.collection_magic_cards.joins(:magic_card).where.not(board_type: 'commander')
        GameChanger.for_cards(rows.distinct.pluck('magic_cards.scryfall_oracle_id')).to_a
      end
    end

    def missing_game_changers
      @missing_game_changers ||= begin
        oracle_ids = @deck_combos.flat_map { |deck_combo| deck_combo.deck_combo_missing_cards.map(&:oracle_id) }
        GameChanger.for_cards(oracle_ids.uniq).index_by(&:oracle_id)
      end
    end
  end
end
