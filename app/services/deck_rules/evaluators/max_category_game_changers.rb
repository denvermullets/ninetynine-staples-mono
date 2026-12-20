module DeckRules
  module Evaluators
    # Caps a single game changer category, on top of whatever max_game_changers allows overall.
    # The category is read off the rule type: max_fast_mana_game_changers counts fast_mana.
    class MaxCategoryGameChangers < MaxGameChangers
      def violation_message
        label = GameChanger::CATEGORIES.fetch(category)
        "Deck has #{counted_game_changers.size} #{label} game changers (limit: #{@rule.value})"
      end

      private

      def counted_game_changers = deck_game_changers.select { |gc| gc.category == category }

      def category = DeckRule::GAME_CHANGER_CATEGORY_RULES.fetch(@rule.rule_type)
    end
  end
end
