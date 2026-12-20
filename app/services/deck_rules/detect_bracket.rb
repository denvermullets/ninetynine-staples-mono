module DeckRules
  # The lowest bracket whose rules the deck passes. When the brackets right above it have the same limits, the
  # rules can't tell them apart, so the highest of them is assumed.
  class DetectBracket < Service
    # brackets and context let a caller with many decks pass in what it loaded for all of them at once
    def initialize(deck:, brackets: nil, context: {})
      @deck = deck
      @brackets = brackets
      @context = context
      @details = []
    end

    def call
      brackets = @brackets || Bracket.enabled.ordered.includes(:deck_rules)
      return { detected_bracket: nil, details: [] } if brackets.empty?

      lowest = brackets.detect { |bracket| bracket_passes?(bracket) }
      detected = highest_with_same_limits(brackets, lowest) if lowest

      {
        detected_bracket: detected,
        game_changer_count: deck_game_changers.size,
        game_changer_categories: game_changer_categories,
        details: @details
      }
    end

    private

    # Left behind by the game changer rules; empty when no such rule ran.
    def deck_game_changers = @context[:deck_game_changers] || []

    # { 'tutor' => 2, 'fast_mana' => 1 }: only what the deck runs, in the official order, uncategorized last
    def game_changer_categories
      counts = deck_game_changers.map(&:category).tally
      counts.slice(*GameChanger::CATEGORIES.keys, nil)
    end

    def highest_with_same_limits(brackets, lowest)
      brackets.drop_while { |bracket| bracket != lowest }
              .take_while { |bracket| limits(bracket) == limits(lowest) }
              .last
    end

    def limits(bracket) = enabled_rules(bracket).map { |rule| [rule.rule_type, rule.value] }.uniq.sort

    def enabled_rules(bracket) = bracket.deck_rules.select(&:enabled)

    def bracket_passes?(bracket)
      rules = enabled_rules(bracket)
      return true if rules.empty?

      rules.all? do |rule|
        evaluator = Evaluators::Base.for(rule.rule_type).new(rule: rule, deck: @deck, context: @context)
        result = evaluator.evaluate
        @details << { bracket_level: bracket.level, rule: rule.name, passed: result[:passed],
                      actual: result[:actual], limit: rule.value }
        result[:passed]
      end
    end
  end
end
