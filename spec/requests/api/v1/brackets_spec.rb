require 'rails_helper'
require 'support/api/v1_helpers'

RSpec.describe 'API v1 bracket', type: :request do
  include_context 'api v1 authenticated request'

  let(:game_changer) { create(:game_changer) }
  let(:spellbook) { { included: [], almost_included: [] } }

  before do
    low = create(:bracket, level: 1)
    create(:deck_rule, bracket: low, rule_type: 'max_game_changers', value: 0)
    create(:deck_rule, bracket: low, rule_type: 'min_cards_in_infinite_combo', value: 3)
    create(:bracket, level: 4)
    allow(CommanderSpellbook::FindCombos).to receive(:call) { spellbook }
  end

  def entry(name, oracle_id: SecureRandom.uuid, quantity: 1)
    { name: name, oracle_id: oracle_id, quantity: quantity }
  end

  def estimate(**body)
    post '/api/v1/bracket', params: body.to_json, headers: api_headers.merge('Content-Type' => 'application/json')
    json_body['detected_bracket_level']
  end

  def combo(size, results)
    { spellbook_id: '1', prerequisites: '', steps: '', results: results, permalink: nil,
      cards: Array.new(size) { |i| { name: "Piece #{i}", oracle_id: nil } } }
  end

  it 'puts a plain list in the lowest bracket' do
    expect(estimate(cards: [entry('Grizzly Bears')])).to eq(1)
    expect(json_body['combos_checked']).to be(true)
  end

  it 'counts a game changer in the deck but not in the command zone' do
    card = entry(game_changer.card_name, oracle_id: game_changer.oracle_id)

    expect(estimate(cards: [card])).to eq(4)
    expect(estimate(cards: [entry('Grizzly Bears')], commanders: [card])).to eq(1)
  end

  it 'counts a two-card infinite combo, not a longer or finite one' do
    spellbook[:included] = [combo(2, 'Infinite mana')]
    expect(estimate(cards: [entry('Piece 0'), entry('Piece 1')])).to eq(4)

    spellbook[:included] = [combo(3, 'Infinite mana'), combo(2, 'Near-win')]
    expect(estimate(cards: [entry('Piece 0'), entry('Piece 1')])).to eq(1)
  end

  it 'asks Spellbook with the lists POST /combos gets, so both share its cache' do
    estimate(cards: [entry('Sol Ring')], commanders: [entry('Urza')])

    expect(CommanderSpellbook::FindCombos).to have_received(:call)
      .with(card_names: ['Urza', 'Sol Ring'], commanders: ['Urza'])
  end

  it 'applies the deck size and copy rules to the list' do
    create(:deck_rule, bracket: Bracket.find_by(level: 1), rule_type: 'max_copies_per_card', value: 1)
    create(:deck_rule, bracket: Bracket.find_by(level: 1), rule_type: 'max_deck_size', value: 100)

    expect(estimate(cards: [entry('Forest', quantity: 99)], commanders: [entry('Urza')])).to eq(1)
    expect(estimate(cards: [entry('Forest', quantity: 100)], commanders: [entry('Urza')])).to eq(4)
    expect(estimate(cards: [entry('Sol Ring', quantity: 2)])).to eq(4)
  end

  it 'still answers when Spellbook fails, and says combos were not checked' do
    allow(CommanderSpellbook::FindCombos).to receive(:call).and_return(error: 'timed out')

    expect(estimate(cards: [entry('Grizzly Bears')])).to eq(1)
    expect(json_body['combos_checked']).to be(false)
  end

  it 'is null when no brackets are set up' do
    Bracket.destroy_all

    expect(estimate(cards: [entry('Grizzly Bears')])).to be_nil
    expect(response).to have_http_status(:ok)
  end

  it 'needs cards, and at most 250' do
    estimate
    expect_api_error(:unprocessable_content, 'parameter_missing')

    estimate(cards: Array.new(251) { |i| entry("Card #{i}") })
    expect_api_error(:unprocessable_content, 'too_many_ids')
  end
end
