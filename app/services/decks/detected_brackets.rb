module Decks
  # -> { collection_id => Bracket }, the detected bracket for a page of decks. Commander decks only,
  # digital ones included.
  #
  # Read from the level saved on the deck. Decks without one go through DeckRules::DetectBracket, so the
  # answer always agrees with the deck builder, and the result is saved for next time. The lookups its
  # rules would repeat for every deck are loaded here once and handed over as context.
  class DetectedBrackets < Service
    def initialize(collections:)
      digital = collections.select(&:digital_deck?)
      with_commander = digital.any? ? Collection.commander_format.where(id: digital.map(&:id)).ids : []
      @decks = collections.select { |deck| deck.commander_deck? || with_commander.include?(deck.id) }
    end

    def call
      return {} if @decks.empty?

      saved = @decks.to_h { |deck| [deck.id, brackets_by_level[deck.detected_bracket_level]] }.compact
      saved.merge(detect_and_save(@decks.reject { |deck| saved.key?(deck.id) }))
    end

    private

    def brackets = @brackets ||= Bracket.enabled.ordered.includes(:deck_rules).to_a

    def brackets_by_level = @brackets_by_level ||= brackets.index_by(&:level)

    def detect_and_save(decks)
      return {} if decks.empty? || brackets.empty?

      detected = detect(decks)
      detected.keys.group_by { |id| detected[id].level }.each do |level, ids|
        Collection.where(id: ids).save_detected_bracket(level)
      end
      detected
    end

    def detect(decks)
      ids = decks.map(&:id)
      game_changers = game_changers_for(ids)
      combos = DeckCombo.where(collection_id: ids).included_infinite.group_by(&:collection_id)

      decks.to_h do |deck|
        context = { deck_game_changers: game_changers.fetch(deck.id, []), infinite_combos: combos.fetch(deck.id, []) }
        result = DeckRules::DetectBracket.call(deck: deck, brackets: brackets, context: context)
        [deck.id, result[:detected_bracket]]
      end.compact
    end

    def game_changers_for(ids)
      by_oracle_id = GameChanger.alphabetical.index_by(&:oracle_id)

      CollectionMagicCard
        .joins(:magic_card)
        .where(collection_id: ids, magic_cards: { scryfall_oracle_id: by_oracle_id.keys })
        .where.not(board_type: 'commander')
        .distinct
        .pluck(:collection_id, 'magic_cards.scryfall_oracle_id')
        .group_by(&:first)
        .transform_values { |rows| by_oracle_id.values_at(*rows.map(&:last)).sort_by(&:card_name) }
    end
  end
end
