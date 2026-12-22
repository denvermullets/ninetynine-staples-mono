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

  # what a deck's page loads into its History section, which has no layout
  context 'when a turbo frame asks' do
    let(:frame) { { 'Turbo-Frame' => 'change_log' } }

    before { log_in(user) }

    it 'answers with the log on its own' do
      get collection_changes_path(collection), headers: frame

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('<turbo-frame id="change_log"', 'Created')
      expect(response.body).not_to include('<html')
    end

    it 'says which printing each change was, both of them for a swap' do
      old, new = %w[1 2].map do |number|
        create(:magic_card, name: 'Sol Ring', card_number: number, image_large: "https://img.test/#{number}.jpg",
                            boxset: create(:boxset, name: "Set #{number}", code: "S#{number}"))
      end
      create(:collection_magic_card, collection: collection, magic_card: old).update!(magic_card: new)

      get collection_changes_path(collection), headers: frame

      text = Nokogiri::HTML(response.body).text.squish
      expect(text).to include('Added Sol Ring Set 1 (S1) #1', 'Swapped Sol Ring Set 1 (S1) #1 → Set 2 (S2) #2')
      expect(response.body).to include('data-card-hover-image-value="https://img.test/1.jpg"',
                                       'data-card-hover-image-value="https://img.test/2.jpg"')
    end

    it 'answers with one entry in full and a way back' do
      batch = collection.collection_changes.first.batch_id

      get collection_changes_path(collection, batch: batch), headers: frame

      expect(response.body).to include('<turbo-frame id="change_log"', 'All changes')
    end
  end

  it "reloads an open log after an edit from the deck's page" do
    deck = create(:collection, user: user, collection_type: 'commander_deck')
    log_in(user)

    patch update_deck_deck_builder_path(deck), params: { name: 'Renamed' }, as: :turbo_stream

    expect(response.body).to include('action="replace" target="change_log"')
  end
end
