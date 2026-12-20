module DeckRules
  # The bracket of a card list 99staples doesn't store as a deck (one imported into the game client, or a
  # precon), judged by the same rules as DetectBracket. Everything the rules would look up on the deck is
  # worked out from the list and handed over as context.
  #
  # cards and commanders are [{ name:, oracle_id:, quantity: }]; cards leaves the commanders out. When
  # Commander Spellbook can't be asked, the list is judged as if it had no combos and combos_checked is
  # false: the real bracket may be higher.
  class EstimateBracket < Service
    def initialize(cards:, commanders: [])
      @cards = cards
      @commanders = commanders
    end

    def call
      found = CommanderSpellbook::CachedCombos.call(card_names: names(@commanders + @cards),
                                                    commanders: names(@commanders))
      result = DetectBracket.call(deck: nil, context: context(found[:combos] || []))

      { detected_bracket: result[:detected_bracket], combos_checked: found[:error].nil? }
    end

    private

    def names(entries) = entries.pluck(:name).uniq

    def context(combos)
      {
        deck_game_changers: GameChanger.for_cards(@cards.pluck(:oracle_id).uniq).alphabetical.to_a,
        infinite_combos: combos.select { |c| c[:results].match?(/infinite/i) }.map { |c| deck_combo(c) },
        deck_card_count: (@cards + @commanders).sum { |card| card[:quantity] },
        card_copy_counts: copy_counts
      }
    end

    def copy_counts
      @cards.reject { |card| Evaluators::Base::BASIC_LAND_NAMES.include?(card[:name]) }
            .group_by { |card| card[:name] }
            .transform_values { |entries| entries.sum { |card| card[:quantity] } }
    end

    # unsaved records, so the combo rule reads them like a stored deck's
    def deck_combo(combo)
      cards = combo[:cards].map { |card| ComboCard.new(card_name: card[:name], oracle_id: card[:oracle_id]) }
      DeckCombo.new(combo_type: 'included', combo: Combo.new(results: combo[:results], combo_cards: cards))
    end
  end
end
