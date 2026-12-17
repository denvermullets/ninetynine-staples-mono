require 'rails_helper'

RSpec.describe 'Boxsets', type: :request do
  # two sets, so the boxset lookup is a real N+1 rather than 50 identical queries the per-request
  # query cache collapses into one
  let(:alpha_set) { create(:boxset, code: 'ALP', name: 'Alpha Set') }
  let(:beta_set) { create(:boxset, code: 'BET', name: 'Beta Set') }

  # no finish factory exists - MagicCardFinish is joined by hand, same as spec/models/magic_card_spec.rb
  def card_with_finishes(boxset, number, *finish_names)
    create(:magic_card, boxset: boxset, card_number: number).tap do |card|
      finish_names.each do |name|
        MagicCardFinish.create!(magic_card: card, finish: Finish.find_or_create_by!(name: name))
      end
    end
  end

  # MagicCardColor is the join behind card.colors, which the color grouping reads
  def card_color(card, *color_names)
    color_names.each do |name|
      MagicCardColor.create!(magic_card: card, color: Color.find_or_create_by!(name: name))
    end
  end

  def queries_for(params)
    queries = []
    subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
      queries << payload[:sql] unless payload[:name].in?(%w[SCHEMA TRANSACTION])
    end

    get load_boxset_path, params: params, as: :turbo_stream

    queries
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  before do
    card_with_finishes(alpha_set, '1', 'nonfoil', 'foil')
    card_with_finishes(alpha_set, '2', 'etched')
    card_with_finishes(beta_set, '3', 'nonfoil')
    card_with_finishes(beta_set, '4', 'foil', 'etched')
  end

  # the table renders card.boxset.keyrune_code and three finish predicates per row, anonymous or
  # not - without the preload that was 50 finishes queries and 50 boxsets queries per page
  describe 'GET load_boxset in table view' do
    it 'loads finishes once for the whole page' do
      expect(queries_for(code: 'all').grep(/FROM "finishes"/).size).to eq(1)
    end

    it 'does not look up boxsets one row at a time' do
      expect(queries_for(code: 'all').grep(/"boxsets"\."id" = /)).to be_empty
    end

    it 'renders' do
      queries_for(code: 'all')

      expect(response).to have_http_status(:success)
    end
  end

  # _visual_card.html.erb reads neither association, so a visual load shouldn't pay for the preload
  describe 'GET load_boxset in visual view' do
    it 'does not preload finishes' do
      expect(queries_for(code: 'all', view_mode: 'visual').grep(/FROM "finishes"/)).to be_empty
    end
  end

  # grouped visual view ships only the headers; each group's tiles load in their own lazy frame.
  # Grouping needs a specific boxset selected, so these pass a real code rather than 'all'
  describe 'GET load_boxset grouped in visual view' do
    before do
      alpha_set.magic_cards.each { |card| card_color(card, 'W') }
    end

    it 'labels the group with the color name and its count' do
      queries_for(code: 'ALP', view_mode: 'visual', grouping: 'color')

      expect(response.body).to match(/White \(2\)/)
    end

    it 'renders one lazy frame per group instead of the tiles' do
      queries_for(code: 'ALP', view_mode: 'visual', grouping: 'color')

      expect(response.body).to include('loading="lazy"', 'src="/load_boxset_group')
      expect(response.body).not_to include('<img')
    end

    it 'carries the filters and the group key into the frame url' do
      queries_for(code: 'ALP', view_mode: 'visual', grouping: 'rarity', search: 'lotus', valuable_only: 'true')

      expect(response.body).to include('group=Rare', 'search=lotus', 'valuable_only=true', 'code=ALP')
    end

    it 'does not load cards or colors for the page' do
      queries = queries_for(code: 'ALP', view_mode: 'visual', grouping: 'color')

      expect(queries.grep(/SELECT "magic_cards"\.\*/)).to be_empty
      expect(queries.grep(/FROM "colors"/).size).to be <= 1
    end
  end

  describe 'GET load_boxset_group' do
    let(:group_set) { create(:boxset, code: 'GRP', name: 'Group Set') }

    def frame_card_ids(params)
      get load_boxset_group_path, params: { code: 'GRP', view_mode: 'visual' }.merge(params)

      response.body.scan(/alt="([^"]+)"/).flatten
    end

    let!(:rare_one) { create(:magic_card, boxset: group_set, card_number: '2', rarity: 'rare', name: 'Rare Two') }
    let!(:rare_two) { create(:magic_card, boxset: group_set, card_number: '1', rarity: 'rare', name: 'Rare One') }
    let!(:common) { create(:magic_card, boxset: group_set, card_number: '3', rarity: 'common', name: 'Common One') }

    before do
      [rare_one, rare_two, common].each { |c| c.update!(image_medium: "https://img.test/#{c.id}.jpg") }
    end

    it 'returns only the requested group, in card number order' do
      expect(frame_card_ids(grouping: 'rarity', group: 'Rare')).to eq(['Rare One', 'Rare Two'])
    end

    it 'wraps the tiles in the frame the page is waiting on' do
      frame_card_ids(grouping: 'rarity', group: 'Rare')

      expect(response.body).to include('<turbo-frame id="group-rarity-rare-1"')
    end

    it 'respects the search filter' do
      expect(frame_card_ids(grouping: 'rarity', group: 'Rare', search: 'Rare One')).to eq(['Rare One'])
    end

    it 'respects the rarity filter' do
      expect(frame_card_ids(grouping: 'rarity', group: 'Rare', rarity: ['common'])).to be_empty
    end

    it 'groups by color' do
      card_color(common, 'R')

      expect(frame_card_ids(grouping: 'color', group: 'Red')).to eq(['Common One'])
      expect(frame_card_ids(grouping: 'color', group: 'Colorless')).to eq(['Rare One', 'Rare Two'])
    end

    it 'rejects a grouping it cannot count' do
      get load_boxset_group_path, params: { code: 'GRP', grouping: 'none', group: 'Rare' }

      expect(response).to have_http_status(:bad_request)
    end

    it 'rejects a request with no specific boxset' do
      get load_boxset_group_path, params: { code: 'all', grouping: 'rarity', group: 'Rare' }

      expect(response).to have_http_status(:bad_request)
    end

    context 'with more cards than one chunk' do
      before do
        stub_const('BoxsetsController::GROUP_PAGE_SIZE', 2)
        create(:magic_card, boxset: group_set, card_number: '4', rarity: 'rare', name: 'Rare Three')
          .update!(image_medium: 'https://img.test/x.jpg')
      end

      it 'caps the first chunk and links to the next one' do
        expect(frame_card_ids(grouping: 'rarity', group: 'Rare')).to eq(['Rare One', 'Rare Two'])
        expect(response.body).to include('group-rarity-rare-2', 'Load more', 'page=2')
      end

      it 'serves the remainder on the next page with no further link' do
        expect(frame_card_ids(grouping: 'rarity', group: 'Rare', page: 2)).to eq(['Rare Three'])
        expect(response.body).not_to include('Load more')
      end
    end
  end

  # the rows come back in a turbo stream with no layout, so the order is read off the row markup
  describe 'GET load_boxset sorted' do
    let(:sorted_set) { create(:boxset, code: 'SRT', name: 'Sorted Set') }

    def rendered_order(params)
      get load_boxset_path, params: params.merge(code: 'SRT'), as: :turbo_stream

      response.body.scan(/expandable-row#toggle"\s+data-card-id="(\d+)"/).flatten.map(&:to_i)
    end

    let!(:cheap) do
      create(:magic_card, boxset: sorted_set, card_number: '1', name: 'Zebra', normal_price: 1, foil_price: 30)
    end
    let!(:pricey) do
      create(:magic_card, boxset: sorted_set, card_number: '2', name: 'Aardvark', normal_price: 20, foil_price: 2)
    end
    let!(:unpriced) do
      create(:magic_card, boxset: sorted_set, card_number: '3', name: 'Mongoose', normal_price: nil, foil_price: nil)
    end

    it 'defaults to card number order' do
      expect(rendered_order({})).to eq([cheap.id, pricey.id, unpriced.id])
    end

    it 'sorts by name' do
      expect(rendered_order(sort: 'name')).to eq([pricey.id, unpriced.id, cheap.id])
    end

    it 'sorts by regular price, unpriced cards last' do
      expect(rendered_order(sort: 'normal_price', direction: 'desc')).to eq([pricey.id, cheap.id, unpriced.id])
    end

    it 'sorts by foil price, unpriced cards last' do
      expect(rendered_order(sort: 'foil_price', direction: 'desc')).to eq([cheap.id, pricey.id, unpriced.id])
    end

    it 'ignores a column it does not sort by' do
      expect(rendered_order(sort: 'id; DROP TABLE magic_cards')).to eq([cheap.id, pricey.id, unpriced.id])
    end
  end
end
