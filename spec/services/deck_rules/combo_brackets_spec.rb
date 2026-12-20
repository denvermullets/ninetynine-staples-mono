require 'rails_helper'

RSpec.describe DeckRules::ComboBrackets do
  let(:deck) { create(:collection, user: create(:user), collection_type: 'commander_deck') }

  before do
    { 1 => 0, 3 => 3, 4 => 6 }.each do |level, game_changers|
      bracket = create(:bracket, level: level, name: "Bracket #{level}")
      create(:deck_rule, bracket: bracket, rule_type: 'max_game_changers', value: game_changers, name: "GC #{level}")
      next if level == 4

      create(:deck_rule, bracket: bracket, rule_type: 'min_cards_in_infinite_combo', value: 3, name: "Combo #{level}")
    end
  end

  def add_combo(size:, type: 'almost_included', results: 'Infinite mana', missing: SecureRandom.uuid)
    combo = Combo.create!(spellbook_id: SecureRandom.uuid, results: results)
    oracle_ids = [missing] + Array.new(size - 1) { SecureRandom.uuid }
    oracle_ids.each_with_index { |id, i| combo.combo_cards.create!(card_name: "Card #{i}", oracle_id: id) }
    deck_combo = deck.deck_combos.create!(combo: combo, combo_type: type)
    deck_combo.deck_combo_missing_cards.create!(card_name: 'Card 0', oracle_id: missing) if type == 'almost_included'
    deck_combo
  end

  def levels = described_class.call(deck: deck, deck_combos: deck.deck_combos.to_a).transform_values(&:level)

  it 'flags an unfinished two-card infinite combo' do
    combo = add_combo(size: 2)

    expect(levels).to eq(combo.id => 4)
  end

  it 'leaves out combos the rules allow' do
    add_combo(size: 3)
    add_combo(size: 2, results: 'Draw a card')

    expect(levels).to be_empty
  end

  it 'counts a missing card that is a game changer' do
    missing = SecureRandom.uuid
    create(:game_changer, oracle_id: missing, card_name: 'Card 0')
    combo = add_combo(size: 3, missing: missing)

    expect(levels).to eq(combo.id => 3)
  end

  it 'flags nothing when the deck is already at that bracket' do
    add_combo(size: 2, type: 'included')
    add_combo(size: 2)

    expect(levels).to be_empty
  end

  it 'is empty for a deck that is not a commander deck' do
    deck.update!(collection_type: 'deck')
    add_combo(size: 2)

    expect(levels).to be_empty
  end
end
