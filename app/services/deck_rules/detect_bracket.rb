module DeckRules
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

      detected = brackets.detect { |bracket| bracket_passes?(bracket) }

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

    def bracket_passes?(bracket)
      rules = bracket.deck_rules.select(&:enabled)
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
