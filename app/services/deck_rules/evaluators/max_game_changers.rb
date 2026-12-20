module DeckRules
  module Evaluators
    class MaxGameChangers < Base
      def evaluate
        count = counted_game_changers.size

        {
          passed: count <= @rule.value,
          actual: count,
          limit: @rule.value,
          rule_name: @rule.name,
          rule_type: @rule.rule_type,
          offending_cards: count > @rule.value ? counted_game_changers.map(&:card_name) : []
        }
      end

      def violation_message
        "Deck has #{counted_game_changers.size} game changers (limit: #{@rule.value})"
      end

      private

      def counted_game_changers = deck_game_changers

      def deck_game_changers
        @context[:deck_game_changers] ||= GameChanger.for_cards(deck_oracle_ids).alphabetical.to_a
      end

      def deck_oracle_ids
        deck_cards
          .where.not(collection_magic_cards: { board_type: 'commander' })
          .distinct
          .pluck('magic_cards.scryfall_oracle_id')
      end
    end
  end
end
