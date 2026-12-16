require 'rails_helper'

# boxset and collection tables each hold a mobile card list and a desktop table; the server sends
# only the one the viewport_width cookie says will show. Checked through load_boxset, whose turbo
# stream renders the shared partials without a layout.
RSpec.describe 'Card list layouts', type: :request do
  let(:user) { create(:user) }
  let(:boxset) { create(:boxset, code: 'LYT') }
  let!(:cards) { create_list(:magic_card, 3, boxset: boxset) }

  def load_boxset
    get load_boxset_path, params: { code: 'LYT' }, as: :turbo_stream
  end

  def queries_during
    queries = []
    subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
      queries << payload[:sql] unless payload[:name].in?(%w[SCHEMA TRANSACTION])
    end
    yield
    queries
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  it 'renders only the desktop table for a wide viewport' do
    cookies[:viewport_width] = '1440'
    load_boxset

    expect(response.body).to include('<table', 'data-card-lists-rendered-value="desktop"')
    expect(response.body).not_to include('data-controller="mobile-card"')
  end

  it 'renders only the mobile cards for a narrow viewport' do
    cookies[:viewport_width] = '390'
    load_boxset

    expect(response.body).to include('data-controller="mobile-card"', 'data-card-lists-rendered-value="mobile"')
    expect(response.body).not_to include('<table')
  end

  it 'renders both when the viewport is unknown' do
    load_boxset

    expect(response.body).to include('<table', 'data-controller="mobile-card"', 'data-card-lists-rendered-value="both"')
  end

  context 'when signed in on a narrow viewport' do
    before do
      post login_path, params: { email: user.email, password: 'password123' }
      collection = create(:collection, user: user)
      cards.each { |card| create(:collection_magic_card, collection: collection, magic_card: card, quantity: 2) }
      cookies[:viewport_width] = '390'
    end

    # each card used to pluck the viewer's collection ids and run four SUMs of its own
    it 'totals the viewer copies in one query for the page' do
      queries = queries_during { load_boxset }

      expect(queries.grep(/SUM\(collection_magic_cards\.proxy_quantity\)/).size).to eq(1)
      expect(queries.grep(/SUM\(.*quantity.*\).*"collection_magic_cards"\."magic_card_id" = /)).to be_empty
    end

    it 'shows each card as owned' do
      load_boxset

      expect(response.body.scan('2 owned').size).to eq(cards.size)
    end
  end
end
