require 'rails_helper'

RSpec.describe DeckBuilder::LoadCards, type: :service do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'deck') }
  let(:magic_card) { create(:magic_card, normal_price: 5.0, foil_price: 10.0, card_type: 'Creature') }

  subject { described_class.call(deck: deck, grouping: 'type', sort_by: 'mana_value') }

  context 'with no cards in the deck' do
    it 'returns empty collections' do
      result = subject
      expect(result[:staged_cards]).to be_empty
      expect(result[:needed_cards]).to be_empty
      expect(result[:owned_cards]).to be_empty
    end

    it 'returns zero stats' do
      result = subject
      expect(result[:stats][:total]).to eq(0)
    end
  end

  context 'with mixed card states' do
    let(:source_collection) { create(:collection, user: user) }

    let!(:staged_card) do
      create(:collection_magic_card,
             collection: deck,
             magic_card: magic_card,
             source_collection_id: source_collection.id,
             staged: true,
             staged_quantity: 2,
             staged_foil_quantity: 0,
             staged_proxy_quantity: 0,
             staged_proxy_foil_quantity: 0,
             quantity: 0,
             foil_quantity: 0)
    end

    let!(:owned_card) do
      create(:collection_magic_card,
             collection: deck,
             magic_card: create(:magic_card, normal_price: 3.0, foil_price: 6.0, card_type: 'Instant',
                                             boxset: create(:boxset)),
             staged: false,
             needed: false,
             quantity: 3,
             foil_quantity: 1)
    end

    let!(:planned_card) do
      create(:collection_magic_card,
             collection: deck,
             magic_card: create(:magic_card, normal_price: 2.0, foil_price: 4.0, card_type: 'Enchantment',
                                             boxset: create(:boxset)),
             source_collection_id: nil,
             staged: true,
             staged_quantity: 3,
             staged_foil_quantity: 0,
             staged_proxy_quantity: 0,
             staged_proxy_foil_quantity: 0,
             quantity: 0,
             foil_quantity: 0)
    end

    let!(:needed_card) do
      create(:collection_magic_card,
             collection: deck,
             magic_card: create(:magic_card, normal_price: 1.0, foil_price: 2.0, card_type: 'Sorcery',
                                             boxset: create(:boxset)),
             staged: false,
             needed: true,
             quantity: 1,
             foil_quantity: 0)
    end

    it 'categorizes cards correctly' do
      result = subject
      expect(result[:staged_cards].count).to eq(2)
      expect(result[:owned_cards].count).to eq(1)
      expect(result[:needed_cards].count).to eq(1)
    end

    it 'calculates stats' do
      result = subject
      expect(result[:stats][:staged]).to eq(2)
      expect(result[:stats][:planned]).to eq(3)
      expect(result[:stats][:owned]).to eq(4) # 3 + 1
      expect(result[:stats][:needed]).to eq(1)
    end

    it 'groups cards' do
      result = subject
      expect(result[:grouped_cards]).to be_a(Hash)
      expect(result[:grouped_cards]).not_to be_empty
    end
  end

  context 'when grouping by the viewer\'s tags' do
    let(:tagged) { create(:magic_card, card_type: 'Creature', scryfall_oracle_id: SecureRandom.uuid) }
    let(:tag) { create(:oracle_tag, :user_created, label: 'pet card') }

    before do
      create(:collection_magic_card, collection: deck, magic_card: tagged, staged: false, needed: false,
                                     quantity: 1, foil_quantity: 0)
      create(:card_oracle_tag, :by_user, oracle_tag: tag, scryfall_oracle_id: tagged.scryfall_oracle_id, user: user)
    end

    def groups(viewer)
      described_class.call(deck: deck, grouping: 'my_tags', sort_by: 'name', viewer: viewer)[:grouped_cards].keys
    end

    it 'groups by the tags the viewer added' do
      expect(groups(user)).to eq(['pet card'])
    end

    it 'shows another viewer the card untagged' do
      expect(groups(create(:user))).to eq(['Untagged'])
    end
  end

  describe 'planned cards the owner has copies of' do
    let(:owned_card) { create(:magic_card, scryfall_oracle_id: SecureRandom.uuid) }
    let(:other_deck) { create(:collection, user: user, collection_type: 'commander_deck') }
    let!(:planned) do
      [owned_card, create(:magic_card, scryfall_oracle_id: SecureRandom.uuid)].map do |card|
        create(:collection_magic_card, collection: deck, magic_card: card, quantity: 0, staged: true,
                                       staged_foil_quantity: 1)
      end
    end

    before do
      reprint = create(:magic_card, scryfall_oracle_id: owned_card.scryfall_oracle_id)
      create(:collection_magic_card, collection: other_deck, magic_card: reprint, quantity: 1)
    end

    def load_for(viewer) = described_class.call(deck: deck, grouping: 'type', sort_by: 'mana_value', viewer: viewer)

    it 'marks them, whichever printing or finish it is and even when it is in another deck' do
      result = load_for(user)

      expect(result[:staged_cards].select(&:owned_elsewhere)).to eq([planned.first])
      expect(result[:stats]).to include(planned: 2, owned_elsewhere: 1)
    end

    it 'tells no one but the owner' do
      [nil, create(:user)].each do |viewer|
        expect(load_for(viewer)[:stats]).to include(planned: 2, owned_elsewhere: 0)
      end
    end
  end
end
