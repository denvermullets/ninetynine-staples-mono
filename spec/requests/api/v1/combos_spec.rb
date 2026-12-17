require 'rails_helper'
require 'support/api/v1_helpers'

RSpec.describe 'API v1 combos', type: :request do
  include_context 'api v1 authenticated request'

  let(:spellbook_combo) do
    { spellbook_id: '4821-5261', prerequisites: 'Mana rocks', steps: "Step 1\nStep 2", results: 'Infinite mana',
      permalink: 'https://commanderspellbook.com/combo/4821-5261', color_identity: 'U', has_banned_card: false,
      missing_cards: [],
      cards: [{ name: 'Dramatic Reversal', oracle_id: 'da46904c-8fb8-44c2-b2ab-775a1cc12ec3' },
              { name: 'Isochron Scepter', oracle_id: 'ddd649f4-dbaf-48ec-8ff7-95581257772d' }] }
  end

  def post_json(path, body)
    post path, params: body.to_json, headers: api_headers.merge('Content-Type' => 'application/json')
  end

  def stored_combo(deck, spellbook_id, combo_type: 'included')
    combo = Combo.create!(spellbook_id: spellbook_id, steps: 'Untap everything', results: 'Infinite mana')
    combo.combo_cards.create!(card_name: 'Dramatic Reversal', oracle_id: SecureRandom.uuid)
    deck.deck_combos.create!(combo: combo, combo_type: combo_type)
    combo
  end

  describe 'GET /api/v1/decks/:deck_id/combos' do
    let(:deck) { create(:collection, user: api_user, collection_type: 'commander_deck') }

    it 'returns the stored included combos without asking Spellbook' do
      stored_combo(deck, '1-2')
      stored_combo(deck, '3-4', combo_type: 'almost_included')
      deck.update!(combos_checked_at: Time.current)
      allow(CommanderSpellbook::FindCombos).to receive(:call)

      get "/api/v1/decks/#{deck.id}/combos", headers: api_headers

      expect(response).to have_http_status(:ok)
      expect(json_body['combos'].pluck('id')).to eq(['1-2'])
      expect(json_body['combos'].first['cards'].first['name']).to eq('Dramatic Reversal')
      expect(CommanderSpellbook::FindCombos).not_to have_received(:call)
    end

    it 'keeps serving stored combos after the deck changes, without asking Spellbook again' do
      stored_combo(deck, '1-2')
      deck.update!(combos_checked_at: 1.day.ago)
      create(:collection_magic_card, collection: deck, magic_card: create(:magic_card))
      allow(CommanderSpellbook::FindCombos).to receive(:call)

      expect { get "/api/v1/decks/#{deck.id}/combos", headers: api_headers }.not_to have_enqueued_job
      expect(json_body['combos'].pluck('id')).to eq(['1-2'])
      expect(CommanderSpellbook::FindCombos).not_to have_received(:call)
    end

    it 'looks up a never-checked deck without storing anything on it' do
      card = create(:magic_card, name: 'Isochron Scepter')
      create(:collection_magic_card, collection: deck, magic_card: card)
      allow(CommanderSpellbook::FindCombos).to receive(:call)
        .and_return(included: [spellbook_combo], almost_included: [])

      get "/api/v1/decks/#{deck.id}/combos", headers: api_headers

      expect(json_body['combos'].pluck('id')).to eq(['4821-5261'])
      expect(CommanderSpellbook::FindCombos).to have_received(:call)
        .with(card_names: ['Isochron Scepter'], commanders: [])
      expect(deck.reload.combos_checked_at).to be_nil
      expect(deck.deck_combos).to be_empty
    end

    it "is a 404 for someone else's private deck" do
      other = create(:collection, user: create(:user), collection_type: 'commander_deck', visibility: 'private')

      get "/api/v1/decks/#{other.id}/combos", headers: api_headers

      expect_api_error(:not_found, 'not_found')
    end

    it 'is a 502 when Spellbook fails for a never-checked deck' do
      allow(CommanderSpellbook::FindCombos).to receive(:call).and_return(error: 'timed out')

      get "/api/v1/decks/#{deck.id}/combos", headers: api_headers

      expect_api_error(:bad_gateway, 'combos_unavailable')
    end
  end

  describe 'POST /api/v1/combos' do
    it 'returns the included combos for a card list' do
      allow(CommanderSpellbook::FindCombos).to receive(:call)
        .and_return(included: [spellbook_combo], almost_included: [])

      post_json '/api/v1/combos', { cards: ['Dramatic Reversal', 'Isochron Scepter'], commanders: ['Urza'] }

      expect(response).to have_http_status(:ok)
      expect(json_body['combos'].first).to include('id' => '4821-5261', 'steps' => "Step 1\nStep 2")
      expect(CommanderSpellbook::FindCombos).to have_received(:call)
        .with(card_names: ['Dramatic Reversal', 'Isochron Scepter'], commanders: ['Urza'])
    end

    it 'caches by card list, whatever the order or case' do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      allow(CommanderSpellbook::FindCombos).to receive(:call)
        .and_return(included: [spellbook_combo], almost_included: [])

      post_json '/api/v1/combos', { cards: ['Isochron Scepter', 'Dramatic Reversal'] }
      post_json '/api/v1/combos', { cards: ['dramatic reversal', 'isochron scepter'] }

      expect(json_body['combos'].size).to eq(1)
      expect(CommanderSpellbook::FindCombos).to have_received(:call).once
    end

    it "doesn't cache a Spellbook error" do
      allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
      allow(CommanderSpellbook::FindCombos).to receive(:call).and_return(error: 'timed out')

      post_json '/api/v1/combos', { cards: ['Isochron Scepter'] }
      expect_api_error(:bad_gateway, 'combos_unavailable')
      post_json '/api/v1/combos', { cards: ['Isochron Scepter'] }

      expect(CommanderSpellbook::FindCombos).to have_received(:call).twice
    end

    it 'needs cards' do
      post_json '/api/v1/combos', {}
      expect_api_error(:unprocessable_content, 'parameter_missing')
    end

    it 'refuses more than 250 cards' do
      post_json '/api/v1/combos', { cards: Array.new(251) { |i| "Card #{i}" } }
      expect_api_error(:unprocessable_content, 'too_many_ids')
    end
  end
end
