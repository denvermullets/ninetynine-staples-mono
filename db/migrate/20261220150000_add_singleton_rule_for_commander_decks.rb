# Commander decks are singleton. The rule is global rather than per bracket: a duplicate makes a deck
# illegal in every bracket, and must not move the bracket it is detected as.
class AddSingletonRuleForCommanderDecks < ActiveRecord::Migration[8.0]
  class DeckRule < ActiveRecord::Base
    self.table_name = 'deck_rules'
  end

  RULE = { name: 'Duplicates', rule_type: 'max_copies_per_card', value: 1, bracket_id: nil }.freeze

  def up
    # an admin may have set one up by hand already
    return if DeckRule.exists?(rule_type: RULE[:rule_type], bracket_id: nil, applies_to: %w[all commander_deck])

    DeckRule.create!(**RULE, applies_to: 'commander_deck')
  end

  def down
    DeckRule.where(**RULE, applies_to: 'commander_deck').delete_all
  end
end
