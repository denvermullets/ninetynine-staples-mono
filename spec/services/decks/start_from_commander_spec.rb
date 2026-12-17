require 'rails_helper'

RSpec.describe Decks::StartFromCommander, type: :service do
  let(:user) { create(:user) }
  let(:commander) { create(:magic_card, name: "Atraxa, Praetors' Voice", can_be_commander: true) }

  it 'makes a commander deck named after the card, described as a brew' do
    deck = described_class.call(user: user, magic_card: commander)[:deck]

    expect(deck).to have_attributes(user: user, name: commander.name, description: 'from Brew This',
                                    collection_type: 'commander_deck')
  end

  it 'puts the card in the command zone as a planned card, so no binder gives up a copy' do
    deck = described_class.call(user: user, magic_card: commander)[:deck]

    expect(deck.commanders.map(&:magic_card)).to eq([commander])
    expect(deck.commanders.first).to have_attributes(staged: true, source_collection_id: nil, staged_quantity: 1)
  end

  it 'refuses a card that cannot be a commander, and makes no deck' do
    card = create(:magic_card, can_be_commander: false)

    result = nil
    expect { result = described_class.call(user: user, magic_card: card) }.not_to change(Collection, :count)
    expect(result).to include(success: false)
  end

  it 'keeps no empty deck when the card cannot be added' do
    allow(DeckBuilder::AddCard).to receive(:call).and_return({ success: false, error: 'nope' })

    result = nil
    expect { result = described_class.call(user: user, magic_card: commander) }.not_to change(Collection, :count)
    expect(result).to eq(success: false, error: 'nope')
  end
end
