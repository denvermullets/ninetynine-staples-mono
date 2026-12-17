require 'rails_helper'

RSpec.describe Collection, type: :model do
  describe 'validations' do
    it 'requires name' do
      collection = build(:collection, name: nil)
      expect(collection).not_to be_valid
      expect(collection.errors[:name]).to be_present
    end

    it 'allows a blank description' do
      expect(build(:collection, description: '')).to be_valid
    end
  end

  describe '#combos_stale?' do
    let(:deck) { create(:collection, collection_type: 'commander_deck') }

    it 'is stale when combos have never been checked' do
      expect(deck.combos_stale?).to be true
    end

    it 'is current when no card changed after the check' do
      create(:collection_magic_card, collection: deck)
      deck.update!(combos_checked_at: 1.minute.from_now)

      expect(deck.combos_stale?).to be false
    end

    it 'is stale when a card was added after the check' do
      deck.update!(combos_checked_at: 1.hour.ago)
      create(:collection_magic_card, collection: deck)

      expect(deck.combos_stale?).to be true
    end
  end

  describe 'scopes' do
    let(:user) { create(:user) }
    let(:other_user) { create(:user) }

    describe '.by_user' do
      it 'returns collections belonging to the given user' do
        collection = create(:collection, user: user)
        create(:collection, user: other_user)

        expect(Collection.by_user(user.id)).to eq([collection])
      end
    end

    describe '.by_type' do
      it 'returns collections matching the given type' do
        binder = create(:collection, user: user, collection_type: 'binder')
        create(:collection, user: user, collection_type: 'deck')

        expect(Collection.by_type('binder')).to eq([binder])
      end
    end

    describe '.decks' do
      it 'returns collections with collection_type "deck"' do
        deck = create(:collection, user: user, collection_type: 'deck')
        create(:collection, user: user, collection_type: 'binder')

        expect(Collection.decks).to include(deck)
      end

      it 'returns collections with collection_type ending in "_deck"' do
        commander_deck = create(:collection, user: user, collection_type: 'commander_deck')
        create(:collection, user: user, collection_type: 'binder')

        expect(Collection.decks).to include(commander_deck)
      end

      it 'does not return non-deck collections' do
        create(:collection, user: user, collection_type: 'binder')

        expect(Collection.decks).to be_empty
      end
    end

    describe '.publicly_listed' do
      it 'returns only public collections, not unlisted or private ones' do
        public_collection = create(:collection, user: user, visibility: 'public')
        create(:collection, user: user, visibility: 'unlisted')
        create(:collection, user: user, visibility: 'private')

        expect(Collection.publicly_listed).to eq([public_collection])
      end
    end

    describe '.viewable_by_link' do
      it 'returns public and unlisted collections, not private ones' do
        public_collection = create(:collection, user: user, visibility: 'public')
        unlisted = create(:collection, user: user, visibility: 'unlisted')
        create(:collection, user: user, visibility: 'private')

        expect(Collection.viewable_by_link).to contain_exactly(public_collection, unlisted)
      end
    end
  end

  describe '#tradeable_cards' do
    let(:user) { create(:user) }

    it 'returns only this collection\'s rows with copies marked for trade' do
      collection = create(:collection, user: user)
      offered = create(:collection_magic_card, :tradeable, collection: collection, quantity: 2)
      create(:collection_magic_card, collection: collection, quantity: 2)
      create(:collection_magic_card, :tradeable, collection: create(:collection, user: user))

      expect(collection.tradeable_cards).to eq([offered])
    end
  end

  describe '.deck_type?' do
    it 'returns true for "deck"' do
      expect(Collection.deck_type?('deck')).to be true
    end

    it 'returns true for types ending in "_deck"' do
      expect(Collection.deck_type?('commander_deck')).to be true
    end

    it 'returns false for non-deck types' do
      expect(Collection.deck_type?('binder')).to be false
    end

    it 'returns falsey for nil' do
      expect(Collection.deck_type?(nil)).to be_falsey
    end
  end

  describe '#total_estimated_value' do
    it 'returns the sum of total_value and proxy_total_value' do
      collection = build(:collection, total_value: 100.50, proxy_total_value: 25.75)
      expect(collection.total_estimated_value).to eq(126.25)
    end
  end

  describe '#total_cards' do
    it 'returns the sum of all quantity fields' do
      collection = build(
        :collection,
        total_quantity: 10,
        total_foil_quantity: 5,
        total_proxy_quantity: 3,
        total_proxy_foil_quantity: 2
      )
      expect(collection.total_cards).to eq(20)
    end
  end

  describe '#total_real_cards' do
    it 'returns the sum of total_quantity and total_foil_quantity' do
      collection = build(:collection, total_quantity: 10, total_foil_quantity: 5)
      expect(collection.total_real_cards).to eq(15)
    end
  end

  describe '#total_proxy_cards' do
    it 'returns the sum of proxy quantities' do
      collection = build(:collection, total_proxy_quantity: 3, total_proxy_foil_quantity: 2)
      expect(collection.total_proxy_cards).to eq(5)
    end
  end

  describe '#deck?' do
    it 'returns true when collection_type is "deck"' do
      expect(build(:collection, collection_type: 'deck').deck?).to be true
    end

    it 'returns false when collection_type is not "deck"' do
      expect(build(:collection, collection_type: 'binder').deck?).to be false
    end
  end

  describe '#commander_deck?' do
    it 'returns true when collection_type is "commander_deck"' do
      expect(build(:collection, collection_type: 'commander_deck').commander_deck?).to be true
    end

    it 'returns false otherwise' do
      expect(build(:collection, collection_type: 'deck').commander_deck?).to be false
    end
  end

  describe 'visibility' do
    it 'defaults to public' do
      expect(Collection.new.visibility).to eq('public')
    end

    it 'rejects anything but public, unlisted or private' do
      expect(build(:collection, visibility: 'friends')).not_to be_valid
    end
  end

  describe '#hidden?' do
    it 'returns true for a private collection' do
      expect(build(:collection, visibility: 'private').hidden?).to be true
    end

    it 'returns false for public and unlisted collections' do
      expect(build(:collection, visibility: 'public').hidden?).to be false
      expect(build(:collection, visibility: 'unlisted').hidden?).to be false
    end
  end

  describe '#publicly_listed?' do
    it 'is true only for a public collection' do
      expect(build(:collection, visibility: 'public').publicly_listed?).to be true
      expect(build(:collection, visibility: 'unlisted').publicly_listed?).to be false
      expect(build(:collection, visibility: 'private').publicly_listed?).to be false
    end
  end

  describe '#in_build_mode?' do
    it 'returns true when staged collection_magic_cards exist' do
      collection = create(:collection)
      create(:collection_magic_card, collection: collection, staged: true)
      expect(collection.in_build_mode?).to be true
    end

    it 'returns false when no staged collection_magic_cards exist' do
      collection = create(:collection)
      create(:collection_magic_card, collection: collection, staged: false)
      expect(collection.in_build_mode?).to be false
    end
  end

  describe '#staged_cards_count' do
    it 'sums staged quantities for staged cards only' do
      collection = create(:collection)
      create(:collection_magic_card, collection: collection, staged: true, staged_quantity: 3, staged_foil_quantity: 2)
      create(:collection_magic_card, collection: collection, staged: true, staged_quantity: 1, staged_foil_quantity: 1)
      create(:collection_magic_card, collection: collection, staged: false, staged_quantity: 10,
                                     staged_foil_quantity: 10)

      expect(collection.staged_cards_count).to eq(7)
    end

    it 'returns 0 when no staged cards exist' do
      collection = create(:collection)
      expect(collection.staged_cards_count).to eq(0)
    end
  end

  describe '#needed_cards_count' do
    it 'sums quantities for needed cards only' do
      collection = create(:collection)
      create(:collection_magic_card, collection: collection, needed: true, quantity: 4, foil_quantity: 1)
      create(:collection_magic_card, collection: collection, needed: true, quantity: 2, foil_quantity: 3)
      create(:collection_magic_card, collection: collection, needed: false, quantity: 99, foil_quantity: 99)

      expect(collection.needed_cards_count).to eq(10)
    end

    it 'returns 0 when no needed cards exist' do
      collection = create(:collection)
      expect(collection.needed_cards_count).to eq(0)
    end
  end

  describe '.aggregate_history' do
    it 'aggregates collection_history across multiple collections' do
      user = create(:user)
      c1 = create(:collection, user: user, collection_history: { '2025-01-01' => 10.0, '2025-01-02' => 20.0 })
      c2 = create(:collection, user: user, collection_history: { '2025-01-01' => 5.0, '2025-01-03' => 15.0 })

      result = Collection.aggregate_history([c1, c2])
      expect(result).to eq({ '2025-01-01' => 15.0, '2025-01-02' => 20.0, '2025-01-03' => 15.0 })
    end

    it 'returns a sorted hash by date' do
      user = create(:user)
      c1 = create(:collection, user: user, collection_history: { '2025-01-03' => 30.0, '2025-01-01' => 10.0 })

      result = Collection.aggregate_history([c1])
      expect(result.keys).to eq(%w[2025-01-01 2025-01-03])
    end

    it 'skips collections without collection_history' do
      user = create(:user)
      c1 = create(:collection, user: user, collection_history: { '2025-01-01' => 10.0 })
      c2 = create(:collection, user: user, collection_history: nil)

      result = Collection.aggregate_history([c1, c2])
      expect(result).to eq({ '2025-01-01' => 10.0 })
    end

    it 'returns an empty hash when no collections have history' do
      expect(Collection.aggregate_history([])).to eq({})
    end
  end
end
