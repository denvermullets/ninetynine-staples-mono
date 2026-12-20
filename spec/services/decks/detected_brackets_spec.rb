require 'rails_helper'

RSpec.describe Decks::DetectedBrackets, type: :service do
  let(:user) { create(:user) }
  let!(:casual) { create(:bracket, level: 2, name: 'Casual') }
  let!(:strong) { create(:bracket, level: 4, name: 'Strong') }

  before do
    create(:deck_rule, bracket: casual, rule_type: 'max_game_changers', value: 0)
    create(:deck_rule, bracket: casual, rule_type: 'min_cards_in_infinite_combo', value: 3)
  end

  def deck(type = 'commander_deck') = create(:collection, user: user, collection_type: type)

  def add_game_changer(deck, **attrs)
    card = create(:magic_card, scryfall_oracle_id: create(:game_changer).oracle_id)
    create(:collection_magic_card, collection: deck, magic_card: card, quantity: 1, **attrs)
  end

  def add_two_card_infinite(deck)
    combo = Combo.create!(spellbook_id: SecureRandom.uuid, results: 'Infinite mana')
    2.times { |i| combo.combo_cards.create!(card_name: "Piece #{i}", oracle_id: SecureRandom.uuid) }
    deck.deck_combos.create!(combo: combo, combo_type: 'included')
  end

  it 'gives each deck the bracket the deck builder would show' do
    plain = deck
    game_changer = deck.tap { |d| add_game_changer(d) }
    in_command_zone = deck.tap { |d| add_game_changer(d, board_type: 'commander') }
    combo = deck.tap { |d| add_two_card_infinite(d) }
    decks = [plain, game_changer, in_command_zone, combo]

    result = described_class.call(collections: decks)

    expect(result.values_at(*decks.map(&:id))).to eq([casual, strong, casual, strong])
    expect(result).to eq(decks.to_h { |d| [d.id, DeckRules::DetectBracket.call(deck: d)[:detected_bracket]] })
  end

  it 'leaves out decks that are not commander decks' do
    expect(described_class.call(collections: [deck('deck')])).to eq({})
  end

  it 'leaves out decks when no brackets are set up' do
    Bracket.destroy_all

    expect(described_class.call(collections: [deck])).to eq({})
  end

  describe 'the level saved on the deck' do
    def saved(deck) = deck.reload.detected_bracket_level

    it 'is filled in without touching updated_at, then used as is' do
      commander_deck = deck

      expect { described_class.call(collections: [commander_deck]) }.not_to(change { commander_deck.reload.updated_at })
      expect(saved(commander_deck)).to eq(2)

      allow(DeckRules::DetectBracket).to receive(:call)
      expect(described_class.call(collections: [commander_deck])).to eq(commander_deck.id => casual)
      expect(DeckRules::DetectBracket).not_to have_received(:call)
    end

    it 'is saved by the deck builder, even from a deck loaded before the level was cleared' do
      commander_deck = deck.tap { |d| d.update!(detected_bracket_level: 2) }
      Collection.clear_detected_brackets

      DeckBuilder::LoadCards.call(deck: commander_deck, grouping: 'type', sort_by: 'name')

      expect(saved(commander_deck)).to eq(2)
    end

    it 'is cleared when a card is added, changed or removed, on that deck only' do
      commander_deck = deck
      other = deck.tap { |d| d.update!(detected_bracket_level: 2) }

      [-> { create(:collection_magic_card, collection: commander_deck, magic_card: create(:magic_card)) },
       -> { commander_deck.collection_magic_cards.first.update!(board_type: 'commander') },
       -> { commander_deck.collection_magic_cards.first.destroy! }].each do |change|
        commander_deck.update_column(:detected_bracket_level, 4)
        change.call
        expect(saved(commander_deck)).to be_nil
      end
      expect(saved(other)).to eq(2)
    end

    it 'is cleared when the combos found in the deck change' do
      commander_deck = deck.tap { |d| d.update!(detected_bracket_level: 2) }

      add_two_card_infinite(commander_deck)

      expect(saved(commander_deck)).to be_nil
    end

    it 'is cleared on every deck when brackets, rules or game changers change' do
      commander_deck = deck

      [-> { casual.update!(enabled: false) }, -> { DeckRule.first.update!(value: 5) },
       -> { create(:game_changer) }, -> { GameChanger.first.destroy! }].each do |change|
        commander_deck.update_column(:detected_bracket_level, 2)
        change.call
        expect(saved(commander_deck)).to be_nil
      end
    end
  end
end
