require 'rails_helper'

# Ids of collections that belong to somebody else, sent to every endpoint that writes to one.
RSpec.describe 'Collection ownership', type: :request do
  let(:user) { create(:user) }
  let(:victim) { create(:user) }
  let(:mine) { create(:collection, user: user) }
  let(:theirs) { create(:collection, user: victim) }
  let(:deck) { create(:collection, user: user, collection_type: 'commander_deck') }
  let(:card) { create(:magic_card, card_uuid: SecureRandom.uuid) }
  let!(:their_row) do
    create(:collection_magic_card, collection: theirs, magic_card: card, card_uuid: card.card_uuid, quantity: 4)
  end

  def log_in
    post login_path, params: { email: user.email, password: 'password123' }
  end

  def card_params(**extra)
    { magic_card_id: card.id, card_uuid: card.card_uuid, quantity: 1, **extra }
  end

  def expect_untouched
    expect(theirs.collection_magic_cards.sole).to have_attributes(id: their_row.id, quantity: 4)
    expect(mine.collection_magic_cards).to be_empty
  end

  context 'when signed in as someone else' do
    before { log_in }

    it 'refuses to change the cards' do
      requests = {
        adjust_collection_magic_cards_path => { collection_id: theirs.id },
        collection_magic_cards_update_path => { collection_id: theirs.id },
        card_scanner_add_path => { collection_id: theirs.id }
      }

      requests.each do |path, ids|
        post path, params: card_params(**ids), as: :turbo_stream
        expect(response).to have_http_status(:not_found), path
      end
      expect_untouched
    end

    it 'refuses a transfer in either direction' do
      create(:collection_magic_card, collection: deck, magic_card: card, card_uuid: card.card_uuid, quantity: 1)

      [[theirs, mine], [deck, theirs]].each do |from, to|
        post transfer_collection_magic_cards_path,
             params: card_params(from_collection_id: from.id, to_collection_id: to.id), as: :turbo_stream
        expect(response).to have_http_status(:not_found)
      end
      expect_untouched
    end

    it 'does not say how many copies they have' do
      get collection_quantity_path, params: { collection_id: theirs.id, magic_card_id: card.id }

      expect(response).to have_http_status(:not_found)
    end

    it 'refuses their collection as the source of a deck card' do
      planned = DeckBuilder::AddCard.call(deck: deck, magic_card_id: card.id)[:card]

      post add_card_deck_builder_path(deck), params: card_params(source_collection_id: theirs.id), as: :turbo_stream
      expect(response).to have_http_status(:not_found)

      post swap_source_deck_builder_path(deck),
           params: { card_id: planned.id, source_collection_id: theirs.id }, as: :turbo_stream
      expect(response).to have_http_status(:not_found)
      expect(deck.collection_magic_cards.sole.source_collection_id).to be_nil
    end

    it 'does not finalize a card already staged from their collection' do
      DeckBuilder::AddCard.call(deck: deck, magic_card_id: card.id, source_collection_id: theirs.id)

      expect(DeckBuilder::Finalize.call(deck: deck)[:success]).to be(false)
      expect_untouched
    end

    it 'ignores a user_id when creating or editing a collection' do
      post collections_path, params: { collection: { name: 'Planted', collection_type: 'deck', user_id: victim.id } }
      patch collection_path(mine), params: { collection: { name: 'Given away', user_id: victim.id } }

      expect(Collection.find_by!(name: 'Planted').user).to eq(user)
      expect(mine.reload).to have_attributes(name: 'Given away', user: user)
    end
  end

  context 'when signed out' do
    it 'asks for a login and changes nothing' do
      post adjust_collection_magic_cards_path, params: card_params(collection_id: theirs.id), as: :turbo_stream
      expect(response).to redirect_to(login_path)

      expect { post collections_path, params: { collection: { name: 'Planted', user_id: victim.id } } }
        .not_to change(Collection, :count)
      expect(response).to redirect_to(login_path)
      expect_untouched
    end
  end
end
