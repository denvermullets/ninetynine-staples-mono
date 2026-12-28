require 'rails_helper'

# Only streams, partials and redirects here, never a layout: CI has no built tailwind.css.
RSpec.describe 'Building a digital deck from real cards', type: :request do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'digital_deck') }
  let(:binder) { create(:collection, user: user, name: 'Trade Binder') }
  let(:cards) do
    ['Sol Ring', 'Arcane Signet'].map { |name| create(:magic_card, name: name, scryfall_oracle_id: SecureRandom.uuid) }
  end
  let!(:rows) do
    cards.map do |card|
      create(:collection_magic_card, collection: deck, magic_card: card, quantity: 0, staged: true, staged_quantity: 1)
    end
  end

  before do
    cards.each { |card| create(:collection_magic_card, collection: binder, magic_card: card, quantity: 1) }
    post login_path, params: { email: user.email, password: 'password123' }
  end

  it 'converts with every card planned and nothing taken from the collection' do
    post convert_to_commander_deck_builder_path(deck)

    expect(response).to redirect_to(deck_builder_path(deck))
    expect(deck.reload.collection_type).to eq('commander_deck')
    expect(deck.collection_magic_cards.planned.count).to eq(2)
    expect(binder.collection_magic_cards.sum(:quantity)).to eq(2)
  end

  it "won't convert someone else's deck" do
    other = create(:collection, user: create(:user), collection_type: 'digital_deck')
    post convert_to_commander_deck_builder_path(other)

    expect(other.reload.collection_type).to eq('digital_deck')
  end

  context 'when converted' do
    before { deck.update!(collection_type: 'commander_deck') }

    def pick(row, **params)
      post swap_source_deck_builder_path(deck, card_id: row.id, source_collection_id: binder.id,
                                               magic_card_id: row.magic_card_id, **params), as: :turbo_stream
    end

    %w[list card].each do |view_mode|
      it "marks planned cards there are copies of in the #{view_mode} view" do
        get deck_builder_path(deck, view_mode: view_mode), headers: { 'Accept' => 'text/vnd.turbo-stream.html' }

        expect(response.body).to match(/planned, have copies/i)
        expect(response.body).to include('Have copies:')
      end
    end

    it 'stages the picked card and moves on to the next' do
      pick(rows.first, one_by_one: true)

      expect(rows.first.reload.source_collection).to eq(binder)
      expect(rows.last.reload).to be_planned
      expect(binder.collection_magic_cards.sum(:quantity)).to eq(2)
      expect(response.body).to include('Source from Collection', 'Skip Card')
    end

    it 'offers a regular copy for a planned foil, and stages it as regular' do
      rows.first.update!(staged_quantity: 0, staged_foil_quantity: 1)
      get swap_source_modal_deck_builder_path(deck, card_id: rows.first.id)
      expect(response.body).to include('1 regular available', 'finish=regular')

      pick(rows.first, finish: 'regular')
      expect(rows.first.reload).to have_attributes(staged_quantity: 1, staged_foil_quantity: 0)
    end

    it 'says so after the last card' do
      pick(rows.last, one_by_one: true)

      expect(response.body).to include('No more cards to source', '1 card staged, 1 still planned')
    end

    it 'just closes the modal when a single card was picked from its menu' do
      pick(rows.first)

      expect(response.body).not_to include('Skip Card')
    end

    it 'skips a card without changing it' do
      get source_next_modal_deck_builder_path(deck, after: rows.first.id)

      expect(response.body).to include('Arcane Signet', 'Trade Binder')
      expect(rows.first.reload).to be_planned
    end

    it 'moves only the staged card when finalized' do
      pick(rows.first)
      DeckBuilder::Finalize.call(deck: deck.reload)

      expect(rows.first.reload).to have_attributes(staged: false, quantity: 1)
      expect(rows.last.reload).to be_planned
      expect(binder.collection_magic_cards.pluck(:magic_card_id)).to eq([cards.last.id])
    end
  end
end
