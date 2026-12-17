require 'rails_helper'

RSpec.describe CollectionRecord::CreateOrUpdate, type: :service do
  let(:collection) { create(:collection) }
  let(:magic_card) { create(:magic_card, normal_price: 5.0, foil_price: 10.0) }
  let(:params) do
    {
      collection_id: collection.id,
      magic_card_id: magic_card.id,
      quantity: quantity,
      foil_quantity: foil_quantity,
      card_uuid: 'test-uuid'
    }
  end

  subject { described_class.new(params:).call }

  context 'when adding a magic card to your collection' do
    let(:quantity) { 2 }
    let(:foil_quantity) { 1 }

    it 'creates a new CollectionMagicCard record' do
      expect { subject }.to change { CollectionMagicCard.count }.by(1)
    end

    it 'updates the collection totals correctly' do
      subject
      collection.reload
      expect(collection.total_quantity).to eq(2)
      expect(collection.total_foil_quantity).to eq(1)
      expect(collection.total_value).to eq((2 * 5.0) + (1 * 10.0))
    end

    it 'returns success with the card name' do
      result = subject
      expect(result).to eq({ action: :success, name: magic_card.name, wants_filled: [] })
    end
  end

  context 'when updating an existing collection quantity' do
    let!(:collection_card) do
      create(:collection_magic_card,
             collection: collection,
             magic_card: magic_card,
             quantity: 1,
             foil_quantity: 1,
             card_uuid: 'test-uuid')
    end
    let(:quantity) { 3 }
    let(:foil_quantity) { 2 }

    it 'updates the CollectionMagicCard record' do
      subject
      collection_card.reload
      expect(collection_card.quantity).to eq(3)
      expect(collection_card.foil_quantity).to eq(2)
    end

    it 'updates the collection totals correctly' do
      # Since we're using increment!, we need to ensure the collection starts with the initial values
      collection.update!(
        total_quantity: 1,
        total_foil_quantity: 1,
        total_value: (1 * 5.0) + (1 * 10.0)
      )

      subject
      collection.reload
      expect(collection.total_quantity).to eq(3)
      expect(collection.total_foil_quantity).to eq(2)
      expect(collection.total_value).to eq((3 * 5.0) + (2 * 10.0))
    end

    it 'returns success with the card name' do
      result = subject
      expect(result).to eq({ action: :success, name: magic_card.name, wants_filled: [] })
    end
  end

  context 'when both quantities are zero / deleting a card from your collection' do
    let!(:collection_card) do
      create(:collection_magic_card,
             collection: collection,
             magic_card: magic_card,
             quantity: 1,
             foil_quantity: 1,
             card_uuid: 'test-uuid')
    end
    let(:quantity) { 0 }
    let(:foil_quantity) { 0 }

    before do
      # Set initial collection totals
      collection.update!(
        total_quantity: 1,
        total_foil_quantity: 1,
        total_value: (1 * 5.0) + (1 * 10.0)
      )
    end

    it 'deletes the CollectionMagicCard record' do
      expect { subject }.to change { CollectionMagicCard.count }.by(-1)
    end

    it 'updates collection totals correctly when card is removed' do
      subject
      collection.reload
      expect(collection.total_quantity).to eq(0)
      expect(collection.total_foil_quantity).to eq(0)
      expect(collection.total_value).to eq(0)
    end

    it 'returns delete action with the card name' do
      result = subject
      expect(result).to eq({ action: :delete, name: magic_card.name, wants_filled: [] })
    end
  end

  context 'when adding copies on top of what the collection holds' do
    subject { described_class.new(params:, add: true).call }

    let(:quantity) { 1 }
    let(:foil_quantity) { 0 }

    it 'creates the record when the collection has none' do
      subject

      expect(CollectionMagicCard.find_by(collection:, magic_card:)).to have_attributes(quantity: 1, foil_quantity: 0)
    end

    context 'when the collection already has the printing' do
      let!(:collection_card) do
        create(:collection_magic_card, collection:, magic_card:, card_uuid: 'test-uuid',
                                       quantity: 1, foil_quantity: 1, proxy_quantity: 2)
      end

      before { collection.update!(total_quantity: 1, total_foil_quantity: 1, total_value: 15.0) }

      it 'adds to every count instead of replacing them' do
        subject

        expect(collection_card.reload)
          .to have_attributes(quantity: 2, foil_quantity: 1, proxy_quantity: 2, proxy_foil_quantity: 0)
      end

      it 'moves the collection totals by just the added copies' do
        subject

        expect(collection.reload).to have_attributes(total_quantity: 2, total_foil_quantity: 1, total_value: 20.0)
      end

      it 'leaves the record alone and says so when nothing is added' do
        params.merge!(quantity: 0)

        expect { expect(subject[:action]).to eq(:nothing_added) }.not_to(change { collection_card.reload.attributes })
      end
    end
  end

  describe 'wants the new copies fill' do
    let(:quantity) { 1 }
    let(:foil_quantity) { 0 }

    it 'returns the owner\'s want the copy fills' do
      want = create(:want_list_item, user: collection.user, magic_card: magic_card)

      expect(subject[:wants_filled]).to contain_exactly(want)
    end

    it 'returns nothing when a staged row goes up' do
      create(:want_list_item, user: collection.user, magic_card: magic_card)
      create(:collection_magic_card, collection: collection, magic_card: magic_card, card_uuid: 'test-uuid',
                                     quantity: 0, staged: true)

      expect(subject[:wants_filled]).to be_empty
    end

    it 'leaves the want on the list' do
      create(:want_list_item, user: collection.user, magic_card: magic_card)

      expect { subject }.not_to(change { WantListItem.count })
    end
  end

  describe 'proxy value of a card that only has a foil price' do
    # a proxy is valued at whichever finish has a price, the same way Collections::UpdateTotals values it
    let(:magic_card) { create(:magic_card, normal_price: nil, foil_price: 8.0) }
    let(:quantity) { 0 }
    let(:foil_quantity) { 0 }

    def save(proxy_quantity)
      described_class.new(params: params.merge(proxy_quantity:)).call
    end

    it 'prices the added proxies at the foil price' do
      save(2)

      expect(collection.reload.proxy_total_value).to eq(16.0)
    end

    it 'comes back to zero once the proxies are removed' do
      save(2)
      save(1)
      save(0)

      expect(collection.reload.proxy_total_value).to eq(0)
    end
  end
end
