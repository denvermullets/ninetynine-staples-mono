require 'rails_helper'

RSpec.describe 'CollectionMagicCards', type: :request do
  let(:user) { create(:user) }
  let(:collection) { create(:collection, user: user) }
  let(:magic_card) { create(:magic_card) }

  describe 'GET /collection_magic_cards/quantity' do
    before { post login_path, params: { email: user.email, password: 'password123' } }

    let!(:first_printing) do
      create(:collection_magic_card, collection: collection, magic_card: magic_card,
                                     card_uuid: 'uuid-one', quantity: 2, foil_quantity: 1)
    end
    let!(:second_printing) do
      create(:collection_magic_card, collection: collection, magic_card: magic_card,
                                     card_uuid: 'uuid-two', quantity: 7, foil_quantity: 0)
    end

    it 'returns every variant for the collection' do
      get collection_quantity_path, params: { collection_id: collection.id, magic_card_id: magic_card.id }

      expect(response.parsed_body.keys)
        .to match_array(%w[quantity foil_quantity proxy_quantity proxy_foil_quantity])
    end

    it 'narrows to the requested printing when a card_uuid is given' do
      get collection_quantity_path,
          params: { collection_id: collection.id, magic_card_id: magic_card.id, card_uuid: 'uuid-two' }

      expect(response.parsed_body['quantity']).to eq(7)
      expect(response.parsed_body['foil_quantity']).to eq(0)
    end

    it 'zeroes out when the card is not in the collection' do
      get collection_quantity_path,
          params: { collection_id: collection.id, magic_card_id: magic_card.id, card_uuid: 'nope' }

      expect(response.parsed_body.values).to all(eq(0))
    end
  end

  describe 'POST /collection_magic_cards/adjust' do
    let(:oracle_id) { SecureRandom.uuid }
    let(:expanded_card) { create(:magic_card, scryfall_oracle_id: oracle_id) }
    let(:other_printing) do
      create(:magic_card, scryfall_oracle_id: oracle_id, boxset: create(:boxset))
    end

    before { post login_path, params: { email: user.email, password: 'password123' } }

    it 'refreshes the frame of the card that was adjusted' do
      post adjust_collection_magic_cards_path,
           params: { collection_id: collection.id, magic_card_id: expanded_card.id, quantity: 3 },
           as: :turbo_stream

      expect(response.body).to include("card_details_#{expanded_card.id}")
    end

    it 'refreshes the expanded row when adjusting a different printing' do
      post adjust_collection_magic_cards_path,
           params: { collection_id: collection.id, magic_card_id: other_printing.id, quantity: 3,
                     refresh_card_id: expanded_card.id, show_other_printings: true },
           as: :turbo_stream

      expect(response.body).to include("card_details_#{expanded_card.id}")
      expect(response.body).not_to include("card_details_#{other_printing.id}")
    end

    it 'renders the other printings table with a hover preview on that table only' do
      post adjust_collection_magic_cards_path,
           params: { collection_id: collection.id, magic_card_id: other_printing.id, quantity: 3,
                     refresh_card_id: expanded_card.id, show_other_printings: true },
           as: :turbo_stream

      expect(response.body).to include('Other Printings You Own')
      expect(response.body.scan('data-controller="card-hover"').size).to eq(1)
    end

    it 'omits the other printings table when the flag is not set' do
      create(:collection_magic_card, collection: collection, magic_card: other_printing)

      post adjust_collection_magic_cards_path,
           params: { collection_id: collection.id, magic_card_id: expanded_card.id, quantity: 3 },
           as: :turbo_stream

      expect(response.body).not_to include('Other Printings You Own')
    end

    it 'offers to take a want the new copies fill off the want list' do
      want = create(:want_list_item, user: user, magic_card: expanded_card)

      post adjust_collection_magic_cards_path,
           params: { collection_id: collection.id, magic_card_id: expanded_card.id, quantity: 1 },
           as: :turbo_stream

      # the card_details frame has a remove button of its own, so look for the toast's wording
      expect(response.body).to include('to cover your want list', 'data-toast-persist-value="true"')
      expect(want.reload).to be_persisted
    end

    it 'does not show the want toast when nothing was filled' do
      post adjust_collection_magic_cards_path,
           params: { collection_id: collection.id, magic_card_id: expanded_card.id, quantity: 1 },
           as: :turbo_stream

      expect(response.body).not_to include('to cover your want list')
    end

    context 'when adding from the Add to collection row' do
      let!(:record) do
        create(:collection_magic_card, collection:, magic_card: expanded_card, card_uuid: expanded_card.card_uuid,
                                       quantity: 1, foil_quantity: 1)
      end

      it 'adds the copies to the ones already in that collection' do
        post adjust_collection_magic_cards_path,
             params: { collection_id: collection.id, magic_card_id: expanded_card.id,
                       card_uuid: expanded_card.card_uuid, quantity: 1, foil_quantity: 0, mode: 'add' },
             as: :turbo_stream

        expect(record.reload).to have_attributes(quantity: 2, foil_quantity: 1)
        expect(response.body).to include("Added #{expanded_card.name} to your collection.")
      end

      it 'refuses an add with no copies rather than touching the record' do
        post adjust_collection_magic_cards_path,
             params: { collection_id: collection.id, magic_card_id: expanded_card.id,
                       card_uuid: expanded_card.card_uuid, quantity: 0, foil_quantity: 0, mode: 'add' },
             as: :turbo_stream

        expect(record.reload).to have_attributes(quantity: 1, foil_quantity: 1)
        expect(response.body).to include('Enter how many copies to add.')
      end
    end

    it "refreshes the mobile card's copies when the form came from there" do
      post adjust_collection_magic_cards_path,
           params: { collection_id: collection.id, magic_card_id: expanded_card.id, quantity: 3 },
           headers: { 'Turbo-Frame' => "mobile_locations_#{expanded_card.id}" },
           as: :turbo_stream

      expect(response.body).to include("mobile_locations_#{expanded_card.id}", 'Your Copies')
      expect(response.body).not_to include("card_details_#{expanded_card.id}")
    end
  end

  describe 'POST /collection_magic_cards/update_trade' do
    let!(:record) do
      create(:collection_magic_card, collection: collection, magic_card: magic_card, quantity: 3, foil_quantity: 1)
    end

    def update_trade(record_id: record.id, trade_quantity: 2, trade_foil_quantity: 1)
      post update_trade_collection_magic_cards_path,
           params: { collection_magic_card_id: record_id, trade_quantity:, trade_foil_quantity: },
           as: :turbo_stream
    end

    context 'when signed in as the owner' do
      before { post login_path, params: { email: user.email, password: 'password123' } }

      it 'marks the copies for trade' do
        update_trade

        expect(response).to have_http_status(:ok)
        expect(record.reload).to have_attributes(trade_quantity: 2, trade_foil_quantity: 1)
      end
    end

    context "when signed in as someone who doesn't own the row" do
      let(:other_user) { create(:user) }

      before { post login_path, params: { email: other_user.email, password: 'password123' } }

      it 'leaves the row alone' do
        update_trade

        expect(record.reload.trade_quantity).to eq(0)
      end
    end

    context 'when signed out' do
      it 'leaves the row alone' do
        update_trade

        expect(record.reload.trade_quantity).to eq(0)
      end
    end
  end
end
