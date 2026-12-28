require 'rails_helper'

RSpec.describe DeckBuilder::FindAvailableSources, type: :service do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'deck') }
  let(:collection_a) { create(:collection, user: user, name: 'Collection A') }
  let(:magic_card) do
    card = create(:magic_card)
    card.update_column(:scryfall_oracle_id, SecureRandom.uuid)
    card
  end

  let!(:staged_card) do
    create(:collection_magic_card,
           collection: deck,
           magic_card: magic_card,
           source_collection_id: collection_a.id,
           staged: true,
           staged_quantity: 1,
           staged_foil_quantity: 0,
           staged_proxy_quantity: 0,
           staged_proxy_foil_quantity: 0,
           quantity: 0,
           foil_quantity: 0)
  end

  let!(:source_card) do
    create(:collection_magic_card,
           collection: collection_a,
           magic_card: magic_card,
           quantity: 3,
           foil_quantity: 0,
           staged: false,
           needed: false)
  end

  subject { described_class.call(card: staged_card, user: user, deck: deck) }

  context 'when user has copies in other collections' do
    it 'returns available sources' do
      results = subject
      expect(results).not_to be_empty
      expect(results.first[:collection_name]).to eq('Collection A')
    end

    it 'marks the current source' do
      results = subject
      expect(results.first[:is_current]).to be true
    end
  end

  context 'when source does not have enough copies' do
    before { source_card.update!(quantity: 0) }

    it 'excludes insufficient sources' do
      results = subject
      expect(results).to be_empty
    end
  end

  context 'when the source only has another finish' do
    before do
      staged_card.update!(staged_quantity: 0, staged_foil_quantity: 1)
      source_card.update!(quantity: 3, foil_quantity: 0)
    end

    it 'offers that finish, and not as the current source' do
      expect(subject.sole).to include(finish: :regular, available: { regular: 3 }, is_current: false)
    end
  end

  it "lists each finish a source has, the row's own first" do
    staged_card.update!(staged_quantity: 0, staged_foil_quantity: 1)
    source_card.update!(foil_quantity: 1, proxy_quantity: 1)

    expect(subject.pluck(:finish)).to eq(%i[foil regular proxy])
    expect(subject.pluck(:is_current)).to eq([true, false, false])
  end

  it 'leaves out a finish without enough copies for the whole row' do
    staged_card.update!(staged_quantity: 0, staged_foil_quantity: 2)
    source_card.update!(foil_quantity: 1)

    expect(subject.pluck(:finish)).to eq([:regular])
  end

  it 'offers a mixed row its own mix as well as a single finish' do
    staged_card.update!(staged_quantity: 1, staged_foil_quantity: 1)
    source_card.update!(foil_quantity: 1)

    expect(subject.pluck(:finish)).to eq([nil, :regular])
    expect(subject.first[:available]).to eq(regular: 3, foil: 1)
  end
end
