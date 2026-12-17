require 'rails_helper'

RSpec.describe CollectionRecord::Transfer, type: :service do
  let(:user) { create(:user) }
  let(:from_collection) {
    create(:collection, user: user, total_quantity: 4, total_foil_quantity: 1, total_value: 30.0)
  }
  let(:to_collection) { create(:collection, user: user) }
  let(:magic_card) { create(:magic_card, normal_price: 5.0, foil_price: 10.0, card_uuid: 'transfer-uuid') }

  let!(:source_card) do
    create(:collection_magic_card,
           collection: from_collection,
           magic_card: magic_card,
           card_uuid: 'transfer-uuid',
           quantity: 4,
           foil_quantity: 1,
           proxy_quantity: 0,
           proxy_foil_quantity: 0)
  end

  let(:params) do
    {
      magic_card_id: magic_card.id,
      from_collection_id: from_collection.id,
      to_collection_id: to_collection.id,
      quantity: quantity,
      foil_quantity: foil_quantity,
      proxy_quantity: 0,
      proxy_foil_quantity: 0
    }
  end

  subject { described_class.call(params: params) }

  context 'when transferring cards' do
    let(:quantity) { 2 }
    let(:foil_quantity) { 1 }

    it 'returns success' do
      expect(subject[:success]).to be true
      expect(subject[:name]).to eq(magic_card.name)
    end

    it 'reduces source card quantity' do
      subject
      source_card.reload
      expect(source_card.quantity).to eq(2)
      expect(source_card.foil_quantity).to eq(0)
    end

    it 'creates or updates destination card' do
      expect { subject }.to change {
        to_collection.collection_magic_cards.count
      }.by(1)

      dest_card = to_collection.collection_magic_cards.first
      expect(dest_card.quantity).to eq(2)
      expect(dest_card.foil_quantity).to eq(1)
    end

    it 'updates source collection totals' do
      subject
      from_collection.reload
      expect(from_collection.total_quantity).to eq(2)
      expect(from_collection.total_foil_quantity).to eq(0)
    end

    it 'updates destination collection totals' do
      subject
      to_collection.reload
      expect(to_collection.total_quantity).to eq(2)
      expect(to_collection.total_foil_quantity).to eq(1)
    end
  end

  context 'when transferring all cards' do
    let(:quantity) { 4 }
    let(:foil_quantity) { 1 }

    it 'destroys the source card' do
      expect { subject }.to change { from_collection.collection_magic_cards.count }.by(-1)
    end
  end

  # the clamp is a model callback (CollectionMagicCard#clamp_trade_quantities); this proves the
  # transfer path reaches it
  context 'when the source row has copies marked for trade' do
    let(:quantity) { 3 }
    let(:foil_quantity) { 1 }

    before { source_card.update!(trade_quantity: 4, trade_foil_quantity: 1) }

    it 'clamps the trade counts to what is left in the source' do
      subject
      source_card.reload
      expect(source_card.trade_quantity).to eq(1)
      expect(source_card.trade_foil_quantity).to eq(0)
    end

    it 'does not carry the trade counts over to the destination' do
      subject
      dest_card = to_collection.collection_magic_cards.first
      expect(dest_card.trade_quantity).to eq(0)
      expect(dest_card.trade_foil_quantity).to eq(0)
    end

    context 'when the transfer only takes copies that were not marked for trade' do
      let(:quantity) { 1 }
      let(:foil_quantity) { 0 }

      before { source_card.update!(trade_quantity: 2, trade_foil_quantity: 1) }

      it 'leaves the trade counts as they were' do
        subject
        source_card.reload
        expect(source_card.trade_quantity).to eq(2)
        expect(source_card.trade_foil_quantity).to eq(1)
      end
    end
  end

  context 'when transferring nothing' do
    let(:quantity) { 0 }
    let(:foil_quantity) { 0 }

    it 'returns an error' do
      expect(subject[:success]).to be false
      expect(subject[:error]).to eq('No cards to transfer')
    end
  end

  context 'when source does not have enough cards' do
    let(:quantity) { 10 }
    let(:foil_quantity) { 0 }

    it 'returns an error' do
      expect(subject[:success]).to be false
      expect(subject[:error]).to eq('Not enough cards to transfer')
    end
  end

  # rows are keyed by (collection, magic_card, card_uuid), so one collection can hold more than
  # one row for the same magic card. Without a card_uuid the source lookup picks an arbitrary row.
  context 'when the collection holds two rows for the same magic card' do
    let(:quantity) { 1 }
    let(:foil_quantity) { 0 }

    let!(:other_row) do
      create(:collection_magic_card,
             collection: from_collection,
             magic_card: magic_card,
             card_uuid: 'second-uuid',
             quantity: 2,
             foil_quantity: 0,
             proxy_quantity: 0,
             proxy_foil_quantity: 0)
    end

    it 'debits the row matching the given card_uuid' do
      described_class.call(params: params.merge(card_uuid: 'second-uuid'))

      expect(other_row.reload.quantity).to eq(1)
      expect(source_card.reload.quantity).to eq(4)
    end

    it 'stamps the destination row with the requested printing' do
      described_class.call(params: params.merge(card_uuid: 'second-uuid'))

      expect(to_collection.collection_magic_cards.pluck(:card_uuid)).to eq(['second-uuid'])
    end

    it 'transfers from the requested row even when the other row is empty' do
      source_card.update!(quantity: 0, foil_quantity: 0)

      result = described_class.call(params: params.merge(card_uuid: 'second-uuid'))

      expect(result[:success]).to be true
      expect(other_row.reload.quantity).to eq(1)
    end

    it 'falls back to the oldest row when no card_uuid is given' do
      described_class.call(params: params)

      expect(source_card.reload.quantity).to eq(3)
      expect(other_row.reload.quantity).to eq(2)
    end
  end

  context 'when moving proxies of a card that only has a foil price' do
    # a proxy is valued at whichever finish has a price, so these are worth the foil price, not $0
    let(:foil_only) { create(:magic_card, normal_price: nil, foil_price: 8.0, card_uuid: 'foil-only-uuid') }
    let(:from_collection) { create(:collection, user: user) }

    before do
      CollectionRecord::CreateOrUpdate.call(params: {
                                              collection_id: from_collection.id, magic_card_id: foil_only.id,
                                              card_uuid: 'foil-only-uuid', proxy_quantity: 3
                                            })
    end

    def transfer(proxy_quantity)
      described_class.call(params: {
                             magic_card_id: foil_only.id, card_uuid: 'foil-only-uuid', proxy_quantity:,
                             from_collection_id: from_collection.id, to_collection_id: to_collection.id
                           })
    end

    it 'leaves both collections matching a full recount after a partial move' do
      transfer(2)

      expect(from_collection.reload.proxy_total_value).to eq(8.0)
      expect(to_collection.reload.proxy_total_value).to eq(16.0)
    end

    it 'takes the whole value out of the source when the row empties' do
      transfer(3)

      expect(from_collection.reload.proxy_total_value).to eq(0)
      expect(to_collection.reload.proxy_total_value).to eq(24.0)
    end
  end
end
