require 'rails_helper'

RSpec.describe Collections::Setup, type: :service do
  let(:user) { create(:user) }

  before do
    create(:collection, user: user, name: 'Binder', collection_type: 'binder', total_value: 100.0)
    create(:collection, user: user, name: 'My Deck', collection_type: 'deck', total_value: 50.0)
  end

  context 'as the collection owner' do
    it 'returns collections and total value' do
      result = described_class.call(user: user, current_user: user)
      expect(result[:collections]).not_to be_empty
      expect(result[:collections_value]).to eq(150.0)
    end

    it 'returns a specific collection when id is provided' do
      coll = user.collections.first
      result = described_class.call(user: user, current_user: user, collection_id: coll.id)
      expect(result[:collection]).to eq(coll)
    end

    it 'filters by collection_type' do
      result = described_class.call(user: user, current_user: user, collection_type: 'deck')
      expect(result[:collections_value]).to eq(50.0)
    end

    it 'uses deck scope when requested' do
      result = described_class.call(user: user, current_user: user, use_deck_scope: true)
      expect(result[:collections_value]).to eq(50.0)
    end
  end

  context 'as a different user' do
    let(:other_user) { create(:user) }

    before do
      user.collections.first.update!(visibility: 'public')
      user.collections.last.update!(visibility: 'private')
    end

    it 'only returns public collections' do
      result = described_class.call(user: user, current_user: other_user)
      expect(result[:collections].all?(&:publicly_listed?)).to be true
    end

    it 'leaves an unlisted collection out of the list and the total' do
      unlisted = create(:collection, user: user, visibility: 'unlisted', total_value: 500)

      result = described_class.call(user: user, current_user: other_user)

      expect(result[:collections]).not_to include(unlisted)
      expect(result[:collections_value]).to eq(user.collections.publicly_listed.sum(:total_value))
    end

    it 'offers only the sets in public collections' do
      shown = create(:boxset, name: 'Shown Set')
      hidden = create(:boxset, name: 'Hidden Set')
      create(:collection_magic_card, collection: user.collections.first, magic_card: create(:magic_card, boxset: shown))
      create(:collection_magic_card, collection: create(:collection, user: user, visibility: 'unlisted'),
                                     magic_card: create(:magic_card, boxset: hidden))

      result = described_class.call(user: user, current_user: other_user)

      expect(result[:boxset_options].pluck(:name)).to eq(['Shown Set'])
    end

    it 'still finds an unlisted collection by its id' do
      unlisted = create(:collection, user: user, visibility: 'unlisted')

      expect(described_class.call(user: user, current_user: other_user, collection_id: unlisted.id)[:collection])
        .to eq(unlisted)
    end
  end
end
