module DeckRules
  module Evaluators
    # Counts the deck as it is being built, so staged copies count, and so does the commander: a second copy
    # of it in the 99 is still a duplicate. Basic lands and cards whose own text lifts the limit are exempt.
    class MaxCopiesPerCard < Base
      ANY_NUMBER = /deck can have any number of cards named/i
      UP_TO = /deck can have up to (\w+) cards named/i
      NUMBER_WORDS = %w[zero one two three four five six seven eight nine ten eleven twelve].freeze

      def evaluate
        {
          passed: offenders.empty?,
          actual: card_copy_counts.values.max || 0,
          limit: @rule.value,
          rule_name: @rule.name,
          rule_type: @rule.rule_type,
          offending_cards: offenders.map { |name, count| offender_label(name, count) }
        }
      end

      def violation_message
        "Only #{@rule.value} #{'copy'.pluralize(@rule.value)} of a card allowed"
      end

      private

      def offenders
        card_copy_counts.select { |name, count| count > limit_for(name) }
      end

      def offender_label(name, count)
        limit = limit_for(name)
        limit == @rule.value ? "#{name} (#{count})" : "#{name} (#{count}, limit #{limit})"
      end

      def limit_for(name) = [@rule.value, card_copy_limits[name]].compact.max

      # { card name => the higher limit its own text gives it }
      def card_copy_limits = @context[:card_copy_limits] || {}

      def card_copy_counts
        @context[:card_copy_counts] ||= begin
          copies = limited_copies.group_by { |row| row.magic_card.scryfall_oracle_id }.values
          @context[:card_copy_limits] = copies.to_h { |rows| [card_name(rows), printed_limit(rows)] }.compact
          copies.to_h { |rows| [card_name(rows), rows.sum(&:decklist_quantity)] }
        end
      end

      def limited_copies
        @deck.collection_magic_cards.includes(:magic_card).reject do |row|
          card = row.magic_card
          card.basic_land? || BASIC_LAND_NAMES.include?(card.name) || card.text.to_s.match?(ANY_NUMBER)
        end
      end

      def card_name(rows) = rows.first.magic_card.name

      def printed_limit(rows)
        word = rows.first.magic_card.text.to_s[UP_TO, 1]
        NUMBER_WORDS.index(word.downcase) if word
      end
    end
  end
end
