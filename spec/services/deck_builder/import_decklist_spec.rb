require 'rails_helper'

RSpec.describe DeckBuilder::ImportDecklist, type: :service do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'digital_deck') }

  let!(:atraxa) { card(name: "Atraxa, Praetors' Voice", can_be_commander: true, normal_price: 10) }
  let!(:sol_ring) { card(name: 'Sol Ring', normal_price: 2) }
  let!(:forest) { card(name: 'Forest', normal_price: 0.1) }

  def card(name:, **) = create(:magic_card, name: name, scryfall_oracle_id: SecureRandom.uuid, **)

  def import(text, into: deck) = described_class.call(deck: into, text: text)

  def row_for(card) = deck.collection_magic_cards.find_by(magic_card: card)

  it 'adds every card as a planned row, on the board its heading names' do
    result = import(<<~LIST)
      Commander
      1 Atraxa, Praetors' Voice (C16) 28

      Deck
      1 Sol Ring (C21) 263 *F*
      12x Forest
    LIST

    expect(result).to eq(success: true, added: 14, unmatched: [])
    expect(deck.collection_magic_cards).to all(be_planned_only)
    expect(row_for(atraxa)).to be_commander
    expect(row_for(sol_ring).board_type).to eq('mainboard')
    expect(row_for(forest).staged_quantity).to eq(12)
  end

  it 'leaves the collection totals at zero' do
    import("4 Sol Ring\n10 Forest")

    expect(deck.reload).to have_attributes(total_quantity: 0, total_value: 0)
    expect(deck.listed_card_count).to eq(14)
    expect(deck.listed_value).to eq(9)
  end

  it 'keeps the sideboard and leaves out the maybeboard' do
    import("Deck\n1 Sol Ring\n\nSideboard\n1 Forest\n\nMaybeboard\n1 Atraxa, Praetors' Voice")

    expect(row_for(forest).board_type).to eq('sideboard')
    expect(row_for(atraxa)).to be_nil
  end

  it 'hands back the lines it could not match, ready to paste again' do
    result = import("1 Sol Ring\n3 Sol Rnig")

    expect(result).to include(success: true, added: 1, unmatched: ['3 Sol Rnig'])
  end

  it 'does not make a commander of a card that cannot be one' do
    import("Commander\n1 Sol Ring")

    expect(row_for(sol_ring).board_type).to eq('mainboard')
  end

  it 'reads as one entry in the change log' do
    import("1 Sol Ring\n1 Forest")

    changes = deck.collection_changes.where(action: 'added')
    expect(changes.pluck(:reason)).to eq(%w[decklist decklist])
    expect(changes.distinct.count(:batch_id)).to eq(1)
  end

  it 'refuses an empty list, one that is too long, and a deck that is not digital' do
    plain = create(:collection, user: user, collection_type: 'commander_deck')

    expect(import(" \n")).to include(success: false)
    expect(import('a' * (described_class::MAX_LENGTH + 1))).to include(success: false)
    expect(import('1 Sol Ring', into: plain)).to include(success: false)
    expect(plain.collection_magic_cards).to be_empty
  end
end
