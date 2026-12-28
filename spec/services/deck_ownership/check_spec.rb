require 'rails_helper'

RSpec.describe DeckOwnership::Check, type: :service do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'digital_deck') }
  let(:binder) { create(:collection, user: user, name: 'Binder', collection_type: 'collection') }
  let(:atraxa) { create(:collection, user: user, name: 'Atraxa', collection_type: 'commander_deck') }
  let(:card) { printing }

  def printing(oracle_id: SecureRandom.uuid, **attributes)
    create(:magic_card, scryfall_oracle_id: oracle_id, normal_price: 2, **attributes)
  end

  def need(magic_card, quantity = 1, **attributes)
    create(:collection_magic_card, collection: deck, magic_card: magic_card, quantity: 0, staged: true,
                                   staged_quantity: quantity, **attributes)
  end

  def own(collection, magic_card, quantity = 1, **attributes)
    create(:collection_magic_card, collection: collection, magic_card: magic_card, quantity: quantity, **attributes)
  end

  def stage(collection, magic_card, source:, quantity: 1)
    own(collection, magic_card, 0, staged: true, staged_quantity: quantity, source_collection: source)
  end

  def result = described_class.call(deck: deck, user: user)

  # { tab => [quantity label, locations] } for the deck's only card, on the tabs it is on
  def placed
    result[:tabs].select { |_tab, rows| rows.any? }
                 .transform_values { |rows| [rows.first.quantity_label, rows.first.locations.map(&:label)] }
  end

  it 'is available when a binder has a copy, whatever the printing' do
    need(card)
    own(binder, printing(oracle_id: card.scryfall_oracle_id))

    expect(placed).to eq(available: ['1', ['1 in Binder']])
  end

  it 'adds up printings in one binder' do
    need(card, 3)
    own(binder, card, 2)
    own(binder, printing(oracle_id: card.scryfall_oracle_id), 0, foil_quantity: 1)

    expect(placed).to eq(available: ['3', ['3 in Binder']])
  end

  it 'counts proxies as owned, and says so' do
    need(card, 2)
    own(binder, card, 1, proxy_quantity: 1)

    expect(placed).to eq(available: ['2', ['2 in Binder (1 proxy)']])
  end

  it 'is in other decks when only a deck has it' do
    need(card)
    own(atraxa, card)

    expect(placed).to eq(in_decks: ['1', ['1 in Atraxa']])
  end

  it 'is on both tabs when it is both free and in a deck, each with its own copies' do
    need(card)
    own(atraxa, card)
    own(binder, card)

    expect(placed).to eq(available: ['1', ['1 in Binder']], in_decks: ['1', ['1 in Atraxa']])
    expect(result).to include(counts: { available: 1, in_decks: 1, missing: 0 }, only_in_decks: 0)
  end

  it 'counts a copy staged for another deck as in that deck' do
    need(card)
    own(binder, card)
    stage(atraxa, card, source: binder)

    expect(placed).to eq(in_decks: ['1', ['1 in Atraxa']])
  end

  it 'never counts more staged copies than the binder has' do
    need(card, 3)
    own(binder, card)
    stage(atraxa, card, source: binder, quantity: 3)

    expect(placed).to eq(in_decks: ['1 of 3', ['1 in Atraxa']], missing: ['2 of 3', []])
  end

  it 'moves a copy staged from one deck to another without counting it twice' do
    need(card, 2)
    own(atraxa, card)
    stage(create(:collection, user: user, name: 'Krenko', collection_type: 'deck'), card, source: atraxa)

    expect(placed).to eq(in_decks: ['1 of 2', ['1 in Krenko']], missing: ['1 of 2', []])
  end

  it 'splits a card over the tabs, pricing only the copies missing' do
    need(card, 10)
    own(binder, card, 6)
    own(atraxa, card, 1)

    expect(placed).to eq(available: ['6 of 10', ['6 in Binder']], in_decks: ['1 of 10', ['1 in Atraxa']],
                         missing: ['3 of 10', []])
    expect(result).to include(counts: { available: 6, in_decks: 1, missing: 3 }, only_in_decks: 1,
                              missing_value: 6.0)
  end

  it 'counts the copies only decks have when the free ones fall short' do
    need(card, 3)
    own(binder, card, 2)
    own(atraxa, card, 2)

    expect(placed).to eq(available: ['2 of 3', ['2 in Binder']], in_decks: ['2 of 3', ['2 in Atraxa']])
    expect(result[:only_in_decks]).to eq(1)
  end

  it 'counts no more copies than the deck needs, but lists them all' do
    need(card, 2)
    own(binder, card, 5)

    expect(placed).to eq(available: ['2', ['5 in Binder']])
  end

  it "ignores needed and planned rows, other digital decks and other people's cards" do
    need(card)
    own(atraxa, card, 1, needed: true)
    own(atraxa, card, 0, staged: true, staged_quantity: 1)
    own(create(:collection, user: user, collection_type: 'digital_deck'), card, 0, staged: true, staged_quantity: 1)
    own(create(:collection, user: create(:user), collection_type: 'collection'), card)

    expect(placed).to eq(missing: ['1', []])
  end

  it 'only counts basic lands, without looking for copies' do
    need(printing(name: 'Forest'), 8)
    need(printing(name: 'Island'), 7)
    allow(DeckOwnership::Locate).to receive(:call).and_call_original

    expect(result).to include(basics: { 'Forest' => 8, 'Island' => 7 }, only_in_decks: 0, missing_value: 0,
                              counts: { available: 0, in_decks: 0, missing: 0 })
    expect(DeckOwnership::Locate).to have_received(:call).with(user: user, oracle_ids: [])
  end

  it 'still looks for snow basics' do
    need(printing(name: 'Snow-Covered Forest'))

    expect(placed).to eq(missing: ['1', []])
  end

  it 'includes the sideboard' do
    need(card, 1, board_type: 'sideboard')

    expect(result[:counts][:missing]).to eq(1)
  end

  it 'has nothing to say about an empty deck' do
    expect(result).to include(counts: { available: 0, in_decks: 0, missing: 0 }, only_in_decks: 0,
                              missing_value: 0)
  end
end
