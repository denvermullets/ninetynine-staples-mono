require 'rails_helper'

# Always asked for as the results frame, which renders no layout: CI has no built tailwind.css. Which tab
# a card belongs on is DeckOwnership::Check's business and covered there.
RSpec.describe 'DeckOwnerships', type: :request do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'digital_deck') }
  let(:card) { create(:magic_card, name: 'Sol Ring', scryfall_oracle_id: SecureRandom.uuid) }

  def sign_in
    post login_path, params: { email: user.email, password: 'password123' }
  end

  def visit_frame(deck, **params)
    get deck_ownership_path(deck, **params), headers: { 'Turbo-Frame' => 'deck_ownership_results' }
  end

  def body = response.body.squish

  before do
    create(:collection_magic_card, collection: deck, magic_card: card, quantity: 0, staged: true, staged_quantity: 1)
  end

  %w[list card].each do |view_mode|
    it "says where the copies are in the #{view_mode} view" do
      binder = create(:collection, user: user, name: 'Binder', collection_type: 'collection')
      create(:collection_magic_card, collection: binder, magic_card: card)
      sign_in
      visit_frame(deck, view_mode: view_mode)

      expect(response).to have_http_status(:ok)
      expect(body).to include('Available (1)', 'In other decks (0)', 'Missing (0)', 'Sol Ring', '1 in Binder')
    end

    it "gives each location its own line in the #{view_mode} view" do
      %w[Atraxa Krenko].each do |name|
        other = create(:collection, user: user, name: name, collection_type: 'commander_deck')
        create(:collection_magic_card, collection: other, magic_card: card)
      end
      sign_in
      visit_frame(deck, view_mode: view_mode)

      lines = Nokogiri::HTML(response.body).css('li').map { |line| line.text.strip }
      expect(lines).to eq(['1 in Atraxa', '1 in Krenko'])
    end
  end

  it 'lists the number of basic lands' do
    forest = create(:magic_card, name: 'Forest', scryfall_oracle_id: SecureRandom.uuid)
    create(:collection_magic_card, collection: deck, magic_card: forest, quantity: 0, staged: true, staged_quantity: 8)
    sign_in
    visit_frame(deck)

    expect(body).to include('Basic lands (not checked):', '8 cards', '8 Forest')
  end

  it 'opens on the asked-for tab, and falls back for options it does not know' do
    sign_in
    visit_frame(deck, tab: 'missing', view_mode: 'grid', grouping: 'zone', sort_by: 'chaos')

    expect(response).to have_http_status(:ok)
    expect(body[/<div data-deck-compare-target="pane" data-tab="missing"[^>]*>/]).not_to include('hidden')
    expect(body[/<div data-deck-compare-target="pane" data-tab="available"[^>]*>/]).to include('hidden')
  end

  it 'sends a logged-out visitor to the login page' do
    visit_frame(deck)

    expect(response).to redirect_to(login_path)
  end

  it "refuses someone else's digital deck and an own deck that isn't digital" do
    sign_in
    [create(:collection, user: create(:user), collection_type: 'digital_deck'),
     create(:collection, user: user, collection_type: 'commander_deck')].each do |other|
      visit_frame(other)

      expect(response).to redirect_to(root_path)
    end
  end
end
