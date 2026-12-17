require 'rails_helper'

RSpec.describe User, type: :model do
  describe 'validations' do
    it 'requires email' do
      user = build(:user, email: nil)
      expect(user).not_to be_valid
      expect(user.errors[:email]).to be_present
    end

    it 'requires email uniqueness (case-insensitive)' do
      create(:user, email: 'test@example.com')
      user = build(:user, email: 'TEST@EXAMPLE.COM')
      expect(user).not_to be_valid
      expect(user.errors[:email]).to include('has already been taken')
    end

    it 'validates email format' do
      user = build(:user, email: 'not-an-email')
      expect(user).not_to be_valid
      expect(user.errors[:email]).to include('is invalid')
    end

    it 'accepts a valid email' do
      user = build(:user, email: 'valid@example.com')
      expect(user).to be_valid
    end

    it 'requires username' do
      user = build(:user, username: nil)
      expect(user).not_to be_valid
      expect(user.errors[:username]).to be_present
    end

    it 'requires username uniqueness (case-insensitive)' do
      create(:user, username: 'Planeswalker')
      user = build(:user, username: 'planeswalker')
      expect(user).not_to be_valid
      expect(user.errors[:username]).to include('has already been taken')
    end

    it 'enforces username uniqueness at the database level' do
      create(:user, username: 'Planeswalker')
      user = build(:user, username: 'PLANESWALKER')
      expect { user.save(validate: false) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it 'validates password minimum length of 10 characters' do
      user = build(:user, password: 'short')
      expect(user).not_to be_valid
      expect(user.errors[:password]).to include('is too short (minimum is 10 characters)')
    end

    it 'accepts a password with exactly 10 characters' do
      user = build(:user, password: 'abcdefghij')
      expect(user).to be_valid
    end

    it 'allows updates without providing a password (allow_nil)' do
      user = create(:user)
      user.username = 'new_username'
      expect(user).to be_valid
    end
  end

  describe 'email normalization' do
    it 'strips whitespace from email' do
      user = create(:user, email: '  test@example.com  ')
      expect(user.email).to eq('test@example.com')
    end

    it 'downcases email' do
      user = create(:user, email: 'Test@EXAMPLE.COM')
      expect(user.email).to eq('test@example.com')
    end

    it 'strips and downcases email together' do
      user = create(:user, email: '  Test@Example.COM  ')
      expect(user.email).to eq('test@example.com')
    end
  end

  describe '#confirmed?' do
    it 'returns true when confirmed_at is set' do
      user = build(:user, confirmed_at: Time.current)
      expect(user.confirmed?).to be true
    end

    it 'returns false when confirmed_at is nil' do
      user = build(:user, confirmed_at: nil)
      expect(user.confirmed?).to be false
    end
  end

  describe '#confirm!' do
    it 'sets confirmed_at' do
      user = create(:user, confirmed_at: nil)
      user.confirm!
      expect(user.reload.confirmed_at).to be_present
    end
  end

  describe '#ordered_collections' do
    let(:user) { create(:user) }

    it 'returns collections ordered by id when no custom order is set' do
      c1 = create(:collection, user: user)
      c2 = create(:collection, user: user)
      c3 = create(:collection, user: user)

      result = user.ordered_collections
      expect(result.map(&:id)).to eq([c1.id, c2.id, c3.id])
    end

    it 'respects collection_order when set' do
      c1 = create(:collection, user: user)
      c2 = create(:collection, user: user)
      c3 = create(:collection, user: user)

      user.update!(collection_order: [c3.id, c1.id, c2.id])

      result = user.ordered_collections
      expect(result.map(&:id)).to eq([c3.id, c1.id, c2.id])
    end

    it 'places collections not in the order at the end' do
      c1 = create(:collection, user: user)
      c2 = create(:collection, user: user)
      create(:collection, user: user)

      user.update!(collection_order: [c2.id])

      result = user.ordered_collections
      expect(result.first.id).to eq(c2.id)
      expect(result.map(&:id)).to include(c1.id)
    end
  end

  describe '#move_collection' do
    let(:user) { create(:user) }
    let!(:c1) { create(:collection, user: user) }
    let!(:c2) { create(:collection, user: user) }
    let!(:c3) { create(:collection, user: user) }

    context 'moving a collection down' do
      it 'swaps the collection with the one below it' do
        user.update!(collection_order: [c1.id, c2.id, c3.id])

        user.move_collection(c1.id, 'down')
        expect(user.collection_order).to eq([c2.id, c1.id, c3.id])
      end
    end

    context 'moving a collection up' do
      it 'swaps the collection with the one above it' do
        user.update!(collection_order: [c1.id, c2.id, c3.id])

        user.move_collection(c3.id, 'up')
        expect(user.collection_order).to eq([c1.id, c3.id, c2.id])
      end
    end

    context 'at boundaries' do
      it 'returns false when trying to move the first collection up' do
        user.update!(collection_order: [c1.id, c2.id, c3.id])
        expect(user.move_collection(c1.id, 'up')).to be false
      end

      it 'returns false when trying to move the last collection down' do
        user.update!(collection_order: [c1.id, c2.id, c3.id])
        expect(user.move_collection(c3.id, 'down')).to be false
      end
    end

    context 'when no custom order exists' do
      it 'initializes order from collection ids and performs the move' do
        result = user.move_collection(c1.id, 'down')
        expect(result).to be_truthy
        expect(user.collection_order).to eq([c2.id, c1.id, c3.id])
      end
    end
  end

  describe '#move_collection to the top' do
    let(:user) { create(:user) }
    let!(:c1) { create(:collection, user: user) }
    let!(:c2) { create(:collection, user: user) }
    let!(:c3) { create(:collection, user: user) }

    it 'moves the collection to the front and shifts the rest down' do
      user.move_collection(c3.id, 'top')
      expect(user.collection_order).to eq([c3.id, c1.id, c2.id])
    end

    it 'returns false when it is already first' do
      expect(user.move_collection(c1.id, 'top')).to be false
    end

    it 'returns false for an unknown direction' do
      expect(user.move_collection(c1.id, 'sideways')).to be false
    end
  end

  describe '#reorder_collections' do
    let(:user) { create(:user) }
    let!(:c1) { create(:collection, user: user) }
    let!(:c2) { create(:collection, user: user) }
    let!(:c3) { create(:collection, user: user) }

    it 'saves the given order' do
      expect(user.reorder_collections([c3.id, c1.id, c2.id].map(&:to_s))).to be true
      expect(user.reload.collection_order).to eq([c3.id, c1.id, c2.id])
    end

    it 'drops ids that belong to someone else' do
      other = create(:collection)

      user.reorder_collections([other.id, c2.id, c1.id, c3.id])
      expect(user.collection_order).to eq([c2.id, c1.id, c3.id])
    end

    it 'keeps collections that were left out at the end' do
      user.update!(collection_order: [c3.id, c2.id, c1.id])

      user.reorder_collections([c1.id])
      expect(user.collection_order).to eq([c1.id, c3.id, c2.id])
    end

    it 'returns false when nothing valid is given' do
      expect(user.reorder_collections(nil)).to be false
      expect(user.collection_order).to eq([])
    end
  end

  describe '#collections_listed_to' do
    let(:user) { create(:user) }
    let!(:shown) { create(:collection, user: user) }
    let!(:unlisted) { create(:collection, user: user, visibility: 'unlisted') }
    let!(:hidden) { create(:collection, user: user, visibility: 'private') }

    it 'lists every collection to the owner' do
      expect(user.collections_listed_to(user)).to contain_exactly(shown, unlisted, hidden)
    end

    it 'lists only public collections to anyone else' do
      expect(user.collections_listed_to(create(:user))).to eq([shown])
      expect(user.collections_listed_to(nil)).to eq([shown])
    end
  end

  describe '#tradeable_cards' do
    let(:user) { create(:user) }

    it 'returns trade-marked rows across the user\'s public collections only' do
      public_binder = create(:collection, user: user, visibility: 'public')
      hidden_binder = create(:collection, user: user, visibility: 'private')
      offered = create(:collection_magic_card, :tradeable, collection: public_binder, quantity: 3)
      create(:collection_magic_card, collection: public_binder, quantity: 3)
      create(:collection_magic_card, :tradeable, collection: hidden_binder, quantity: 3)
      create(:collection_magic_card, :tradeable, collection: create(:collection, user: user, visibility: 'unlisted'),
                                                 quantity: 3)
      create(:collection_magic_card, :tradeable, collection: create(:collection, visibility: 'public'))

      expect(user.tradeable_cards).to eq([offered])
    end
  end

  describe '#offerable_cards' do
    let(:user) { create(:user) }
    let(:public_binder) { create(:collection, user: user, visibility: 'public') }

    it 'returns every real copy in the user\'s public collections, marked for trade or not' do
      listed = create(:collection_magic_card, :tradeable, collection: public_binder, quantity: 3)
      unlisted = create(:collection_magic_card, collection: public_binder, quantity: 3)
      create(:collection_magic_card, collection: create(:collection, user: user, visibility: 'private'), quantity: 3)
      create(:collection_magic_card, collection: create(:collection, visibility: 'public'), quantity: 3)

      expect(user.offerable_cards).to contain_exactly(listed, unlisted)
    end

    it 'leaves out proxies, staged rows and cards the deck still needs' do
      create(:collection_magic_card, collection: public_binder, quantity: 0, proxy_quantity: 2)
      create(:collection_magic_card, collection: public_binder, quantity: 0, staged: true, staged_quantity: 1)
      create(:collection_magic_card, collection: public_binder, quantity: 1, needed: true)

      expect(user.offerable_cards).to be_empty
    end
  end
end
