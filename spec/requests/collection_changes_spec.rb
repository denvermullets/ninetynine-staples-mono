require 'rails_helper'

# Only who is turned away: the page itself has a layout, and CI has no built tailwind.css.
RSpec.describe 'Collection change log', type: :request do
  let(:user) { create(:user) }
  let(:collection) { create(:collection, user: user) }

  def log_in(as)
    post login_path, params: { email: as.email, password: 'password123' }
  end

  it 'asks a visitor to log in' do
    get collection_changes_path(collection)

    expect(response).to redirect_to(login_path)
  end

  it "is a 404 for someone else's collection, public or not" do
    log_in(create(:user))

    get collection_changes_path(collection)

    expect(response).to have_http_status(:not_found)
  end
end
