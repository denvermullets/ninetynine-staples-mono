require 'rails_helper'

# Only streams, partials and redirects here, never a layout: CI has no built tailwind.css.
RSpec.describe 'Digital decks', type: :request do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'digital_deck') }
  let!(:card) do
    create(:magic_card, name: 'Sol Ring', can_be_commander: true, scryfall_oracle_id: SecureRandom.uuid)
  end
  let(:row) do
    create(:collection_magic_card, collection: deck, magic_card: card, quantity: 0, staged: true, staged_quantity: 1)
  end

  before { post login_path, params: { email: user.email, password: 'password123' } }

  describe 'POST import_decklist' do
    it 'goes back to the deck when every line matched' do
      post import_decklist_deck_builder_path(deck), params: { decklist: '1 Sol Ring' }, as: :turbo_stream

      expect(response).to redirect_to(deck_builder_path(deck))
      expect(deck.collection_magic_cards.count).to eq(1)
    end

    # Turbo follows the redirect with the form's own Accept header. The Turbo-Frame header keeps the layout out.
    it 'lands on the deck page itself, not a stream for a page that is not open' do
      accept = 'text/vnd.turbo-stream.html, text/html, application/xhtml+xml'
      get deck_builder_path(deck), headers: { 'Accept' => accept, 'Turbo-Frame' => 'deck_modal' }

      expect(response.media_type).to eq('text/html')
      expect(response.body).to include('data-controller="deck-builder"')
      expect(response.body).not_to include('tailwind')
    end

    it 'still redraws an open deck page when only a stream is asked for' do
      get deck_builder_path(deck, sort_by: 'name'), headers: { 'Accept' => 'text/vnd.turbo-stream.html' }

      expect(response.media_type).to eq('text/vnd.turbo-stream.html')
    end

    it 'comes back with the lines that did not match' do
      post import_decklist_deck_builder_path(deck), params: { decklist: "1 Sol Ring\n2 Sol Rnig" }, as: :turbo_stream

      expect(response.body).to include('target="decklist_import"', 'Added 1 card.', '2 Sol Rnig')
    end

    it "refuses someone else's deck" do
      other = create(:collection, user: create(:user), collection_type: 'digital_deck')
      post import_decklist_deck_builder_path(other), params: { decklist: '1 Sol Ring' }, as: :turbo_stream

      expect(response).to redirect_to(root_path)
      expect(other.collection_magic_cards).to be_empty
    end
  end

  %w[list card].each do |view_mode|
    it "shows no staging in the #{view_mode} view" do
      row
      patch set_commander_deck_builder_path(deck, card_id: row.id, view_mode: view_mode), as: :turbo_stream

      expect(response.body).to include('Sol Ring', 'target="deck_bracket"')
      expect(response.body).not_to match(/planned|Finalize|swap-source|Source from Collection/i)
    end
  end

  it 'offers no proxies or planned copies in the add-card search' do
    get search_deck_builder_path(deck, q: 'Sol Ring')

    expect(response.body).to include('Sol Ring', 'Regular')
    expect(response.body).not_to match(/proxy|Add as Planned/i)
  end

  it 'can add more of a card the deck already has' do
    row
    get search_deck_builder_path(deck, q: 'Sol Ring')

    expect(response.body).to include('Already in deck', 'click->add-card#addNew')
  end

  it "doesn't point to the My Collection tab it doesn't have" do
    get search_deck_builder_path(deck, q: 'Sol Ring qty>=1')

    expect(response.body).to include('does not work here')
    expect(response.body).not_to include('My Collection')
  end

  it 'offers no proxies when changing a quantity' do
    get edit_quantity_modal_deck_builder_path(deck, card_id: row.id)

    expect(response.body).to include('Regular')
    expect(response.body).not_to include('Proxy')
  end

  it 'says why a deck with owned cards cannot become digital' do
    plain = create(:collection, user: user, collection_type: 'deck')
    create(:collection_magic_card, collection: plain, magic_card: card)
    patch update_deck_deck_builder_path(plain), params: { collection_type: 'digital_deck' }, as: :turbo_stream

    expect(CGI.unescapeHTML(response.body)).to include("can't become a digital deck")
    expect(plain.reload.collection_type).to eq('deck')
  end

  it "says deleting one doesn't touch the collection" do
    row
    get confirm_destroy_collection_path(deck), headers: { 'Turbo-Frame' => 'deck_modal' }

    expect(CGI.unescapeHTML(response.body)).to include("1 card. Your collection isn't affected")
  end
end
