require 'rails_helper'

RSpec.describe DeckRules::Evaluators::MaxCategoryGameChangers do
  let(:deck) { create(:collection, user: create(:user), collection_type: 'commander_deck') }
  let(:boxset) { create(:boxset) }
  let(:rule) { create(:deck_rule, rule_type: 'max_fast_mana_game_changers', value: 1) }
  let(:evaluator) { described_class.new(rule: rule, deck: deck) }

  def add_game_changer(name, category)
    gc = create(:game_changer, card_name: name, category: category)
    card = create(:magic_card, boxset: boxset, scryfall_oracle_id: gc.oracle_id, name: name)
    create(:collection_magic_card, collection: deck, magic_card: card, quantity: 1)
  end

  it 'ignores game changers outside its category' do
    add_game_changer('Mox Opal', 'fast_mana')
    add_game_changer('Demonic Tutor', 'tutor')
    add_game_changer('Uncategorized Card', nil)

    expect(evaluator.evaluate).to include(passed: true, actual: 1, offending_cards: [])
  end

  it 'names only the cards in its category when over the limit' do
    add_game_changer('Mox Opal', 'fast_mana')
    add_game_changer('Mana Vault', 'fast_mana')
    add_game_changer('Demonic Tutor', 'tutor')

    expect(evaluator.evaluate).to include(passed: false, actual: 2, offending_cards: ['Mana Vault', 'Mox Opal'])
    expect(evaluator.violation_message).to eq('Deck has 2 Permanent Fast Mana game changers (limit: 1)')
  end

  it 'is the evaluator for every category rule type' do
    DeckRule::GAME_CHANGER_CATEGORY_RULES.each_key do |rule_type|
      expect(DeckRules::Evaluators::Base.for(rule_type)).to eq(described_class)
    end
  end
end
