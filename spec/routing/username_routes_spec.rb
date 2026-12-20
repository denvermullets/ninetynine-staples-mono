require 'rails_helper'

RSpec.describe 'username routes', type: :routing do
  # a dot in the username must not be read as the start of a format
  %w[janedoe jane.doe jane.doe.json].each do |username|
    context "with the username #{username}" do
      {
        '/collections/%s' => 'collections#show',
        '/collections/%s/overview' => 'collections#overview',
        '/collections/%s/stats' => 'collection_stats#show',
        '/collections/%s/sets' => 'collection_sets#index',
        '/collections/%s/proxies' => 'collection_proxies#show',
        '/collections/%s/reserved' => 'collection_reserved#show',
        '/collections/%s/movers' => 'collection_movers#show',
        '/collections/%s/sell' => 'collection_sell#show',
        '/collections/%s/brew' => 'brew#index',
        '/collections/%s/trades' => 'collection_trades#show',
        '/collections/%s/wants' => 'collection_wants#show',
        '/decks/%s' => 'decks#index',
        '/game-tracker/%s' => 'game_tracker#show',
        '/game-tracker/%s/decks' => 'game_tracker/tracked_decks#index',
        '/game-tracker/%s/games' => 'game_tracker/commander_games#index'
      }.each do |path, action|
        it "routes #{path} to #{action}" do
          expect(get: format(path, username)).to route_to(action, username: username)
        end
      end

      it 'routes the paths with a second segment' do
        expect(get: "/collections/#{username}/5")
          .to route_to('collections#show', username: username, collection_id: '5')
        expect(get: "/collections/#{username}/stats/cards")
          .to route_to('collection_stats#section', username: username, section: 'cards')
        expect(get: "/collections/#{username}/sets/TST")
          .to route_to('collection_sets#show', username: username, code: 'TST')
        expect(get: "/decks/#{username}/5")
          .to route_to('collections#show_decks', username: username, collection_id: '5')
        expect(get: "/game-tracker/#{username}/decks/3")
          .to route_to('game_tracker/tracked_decks#show', username: username, id: '3')
        expect(get: "/game-tracker/#{username}/games/3")
          .to route_to('game_tracker/commander_games#show', username: username, id: '3')
      end
    end
  end

  it 'still sends the game tracker forms to their own actions' do
    expect(get: '/game-tracker/decks/new').to route_to('game_tracker/tracked_decks#new')
    expect(get: '/game-tracker/games/new').to route_to('game_tracker/commander_games#new')
  end

  it 'builds a path with the dot in it' do
    expect(collection_show_path('jane.doe', 5)).to eq('/collections/jane.doe/5')
    expect(game_tracker_path('jane.doe')).to eq('/game-tracker/jane.doe')
  end
end
