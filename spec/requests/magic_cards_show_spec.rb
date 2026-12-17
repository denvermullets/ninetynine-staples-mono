require 'rails_helper'

# show renders the card details partial on its own, no layout, so this does not need a built
# tailwind.css. It has to hand the partial the same locals the boxset_card route does: the partial
# reads card_locations, collections and editable, and a bare { card: } raised NoMethodError.
RSpec.describe 'MagicCards#show', type: :request do
  let(:card) { create(:magic_card) }

  it 'renders the card details for a visitor who is not signed in' do
    get magic_card_path(card)

    expect(response).to have_http_status(:ok)
  end

  it 'renders the card details for a signed-in user' do
    user = create(:user)
    create(:collection, user: user)
    post login_path, params: { email: user.email, password: 'password123' }

    get magic_card_path(card)

    expect(response).to have_http_status(:ok)
  end
end
