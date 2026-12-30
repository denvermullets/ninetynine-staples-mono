require 'rails_helper'
require 'support/api/v1_helpers'

RSpec.describe 'API v1 following', type: :request do
  include_context 'api v1 authenticated request'

  let(:data) { json_body['data'] }

  def follow(username)
    create(:user, username: username).tap { |user| create(:follow, follower: api_user, followed: user) }
  end

  describe 'GET /api/v1/following' do
    it 'lists the players the user follows by username, whatever its case' do
      %w[zed Bea amy].each { |username| follow(username) }

      get '/api/v1/following', headers: api_headers

      expect(response).to have_http_status(:ok)
      expect(data.pluck('username')).to eq(%w[amy Bea zed])
    end

    it 'leaves out followers, strangers and who other people follow' do
      followed = follow('amy')
      create(:follow, follower: create(:user), followed: api_user)
      create(:follow, follower: followed, followed: create(:user))

      get '/api/v1/following', headers: api_headers

      expect(data.pluck('id')).to eq([followed.id])
    end

    it 'counts only public decks and gives away nothing else' do
      amy = follow('amy')
      bea = follow('bea')
      create(:collection, user: amy, collection_type: 'commander_deck')
      create(:collection, user: amy, collection_type: 'deck')
      create(:collection, user: amy, collection_type: 'deck', visibility: 'private')
      create(:collection, user: amy, collection_type: 'deck', visibility: 'unlisted')
      create(:collection, user: amy, collection_type: 'binder')

      get '/api/v1/following', headers: api_headers

      expect(data).to eq([{ 'id' => amy.id, 'username' => 'amy', 'public_deck_count' => 2 },
                          { 'id' => bea.id, 'username' => 'bea', 'public_deck_count' => 0 }])
    end

    it 'is an empty page for someone who follows nobody' do
      get '/api/v1/following', headers: api_headers

      expect(json_body).to eq('data' => [], 'meta' => { 'page' => 1, 'per_page' => 25, 'total' => 0 })
    end

    it 'paginates' do
      %w[amy bea cat].each { |username| follow(username) }

      get '/api/v1/following', params: { per_page: 2, page: 2 }, headers: api_headers

      expect(data.pluck('username')).to eq(['cat'])
      expect(json_body['meta']).to eq('page' => 2, 'per_page' => 2, 'total' => 3)
    end

    it 'rejects a request with no token' do
      get '/api/v1/following', headers: { 'Accept' => 'application/json' }

      expect_api_error(:unauthorized, 'unauthorized')
    end
  end
end
