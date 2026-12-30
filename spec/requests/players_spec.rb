require 'rails_helper'

# Asked for as a frame request, which renders no layout - CI cannot build the one the page has.
RSpec.describe 'Players', type: :request do
  let(:user) { create(:user, username: 'searcher') }
  let!(:other) { create(:user, username: 'other.person') }
  let(:frame) { { 'Turbo-Frame' => 'players' } }

  def sign_in(user)
    post login_path, params: { email: user.email, password: 'password123' }
  end

  it 'sends a logged-out visitor to the login page' do
    get players_path(q: 'other')

    expect(response).to redirect_to(login_path)
  end

  it 'lists matches with a follow button' do
    sign_in(user)

    get players_path(q: 'per'), headers: frame

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('other.person', "follow_user_#{other.id}")
  end

  it 'comes back to the same results after a follow, so the button has a frame to land in' do
    sign_in(user)

    post follows_path, params: { username: other.username }, headers: { 'HTTP_REFERER' => players_url(q: 'per') }
    expect(response).to redirect_to(players_url(q: 'per'))

    get players_path(q: 'per'), headers: { 'Turbo-Frame' => "follow_user_#{other.id}" }
    expect(response.body).to include('Unfollow other.person')
  end

  it 'serves an empty search and one that finds nobody' do
    sign_in(user)

    [nil, 'nobody'].each do |query|
      get players_path(q: query), headers: frame
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('other.person')
    end
  end
end
