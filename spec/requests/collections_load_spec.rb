require 'rails_helper'

# Only the turbo stream renders here, never a layout: CI has no built tailwind.css.
RSpec.describe 'Collections load', type: :request do
  let(:user) { create(:user) }
  let(:collection) { create(:collection, user: user) }

  # tokens, emblems and art series cards come from Scryfall without a rarity
  it 'renders the table for a card that has no rarity' do
    token = create(:magic_card, name: 'Human', rarity: nil, card_type: 'Token Creature - Human')
    create(:collection_magic_card, collection: collection, magic_card: token)

    get load_collection_path, params: { username: user.username, collection_id: collection.id },
                              as: :turbo_stream

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('Human', 'ss-common')
  end
end
