require 'rails_helper'

RSpec.describe DeckRules::Evaluators::MaxCopiesPerCard do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'commander_deck') }
  let(:boxset) { create(:boxset) }
  let(:bracket) { create(:bracket, level: 1) }
  let(:rule) { create(:deck_rule, bracket: bracket, rule_type: 'max_copies_per_card', value: 1, name: 'Max 1 Copy') }

  describe '#evaluate' do
    context 'with no cards' do
      it 'passes' do
        result = described_class.new(rule: rule, deck: deck).evaluate

        expect(result[:passed]).to be true
        expect(result[:actual]).to eq(0)
      end
    end

    context 'with cards within limit' do
      before do
        card = create(:magic_card, boxset: boxset, name: 'Lightning Bolt')
        create(:collection_magic_card, collection: deck, magic_card: card, quantity: 1)
      end

      it 'passes' do
        result = described_class.new(rule: rule, deck: deck).evaluate

        expect(result[:passed]).to be true
        expect(result[:actual]).to eq(1)
      end
    end

    context 'with cards exceeding limit' do
      before do
        card = create(:magic_card, boxset: boxset, name: 'Lightning Bolt')
        create(:collection_magic_card, collection: deck, magic_card: card, quantity: 3)
      end

      it 'fails with offending cards' do
        result = described_class.new(rule: rule, deck: deck).evaluate

        expect(result[:passed]).to be false
        expect(result[:actual]).to eq(3)
        expect(result[:offending_cards]).to include(match(/Lightning Bolt/))
      end
    end

    context 'with basic lands' do
      before do
        card = create(:magic_card, boxset: boxset, name: 'Plains')
        create(:collection_magic_card, collection: deck, magic_card: card, quantity: 10)
      end

      it 'excludes basic lands' do
        result = described_class.new(rule: rule, deck: deck).evaluate

        expect(result[:passed]).to be true
        expect(result[:actual]).to eq(0)
      end
    end

    context 'with commanders' do
      let(:commander) { create(:magic_card, boxset: boxset, name: 'Thassa') }

      before { create(:collection_magic_card, collection: deck, magic_card: commander, board_type: 'commander') }

      it 'passes with the commander alone' do
        expect(described_class.new(rule: rule, deck: deck).evaluate[:passed]).to be true
      end

      it 'fails when the commander is also in the mainboard' do
        create(:collection_magic_card, collection: deck, magic_card: commander, board_type: 'mainboard')

        expect(described_class.new(rule: rule, deck: deck).evaluate[:offending_cards]).to eq(['Thassa (2)'])
      end
    end

    it 'adds up different printings of a card' do
      oracle_id = SecureRandom.uuid
      2.times do
        card = create(:magic_card, boxset: boxset, name: 'Sol Ring', scryfall_oracle_id: oracle_id)
        create(:collection_magic_card, collection: deck, magic_card: card)
      end

      expect(described_class.new(rule: rule, deck: deck).evaluate[:offending_cards]).to eq(['Sol Ring (2)'])
    end

    it 'counts staged copies' do
      card = create(:magic_card, boxset: boxset, name: 'Sol Ring')
      create(:collection_magic_card, collection: deck, magic_card: card)
      create(:collection_magic_card, collection: deck, magic_card: card, quantity: 0, staged: true, staged_quantity: 1)

      expect(described_class.new(rule: rule, deck: deck).evaluate[:offending_cards]).to eq(['Sol Ring (2)'])
    end

    it 'exempts snow-covered basics' do
      card = create(:magic_card, boxset: boxset, name: 'Snow-Covered Island', card_type: 'Basic Snow Land — Island')
      create(:collection_magic_card, collection: deck, magic_card: card, quantity: 10)

      expect(described_class.new(rule: rule, deck: deck).evaluate[:passed]).to be true
    end

    it 'exempts cards a deck can have any number of' do
      card = create(:magic_card, boxset: boxset, name: 'Relentless Rats',
                                 text: 'A deck can have any number of cards named Relentless Rats.')
      create(:collection_magic_card, collection: deck, magic_card: card, quantity: 30)

      expect(described_class.new(rule: rule, deck: deck).evaluate[:passed]).to be true
    end

    it 'holds a card to the higher limit in its own text' do
      card = create(:magic_card, boxset: boxset, name: 'Seven Dwarves',
                                 text: 'A deck can have up to seven cards named Seven Dwarves.')
      row = create(:collection_magic_card, collection: deck, magic_card: card, quantity: 7)
      expect(described_class.new(rule: rule, deck: deck).evaluate[:passed]).to be true

      row.update!(quantity: 8)
      expect(described_class.new(rule: rule, deck: deck.reload).evaluate[:offending_cards])
        .to eq(['Seven Dwarves (8, limit 7)'])
    end
  end

  describe '#violation_message' do
    it 'states the limit' do
      expect(described_class.new(rule: rule, deck: deck).violation_message).to eq('Only 1 copy of a card allowed')
    end
  end
end
