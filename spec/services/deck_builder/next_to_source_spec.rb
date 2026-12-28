require 'rails_helper'

RSpec.describe DeckBuilder::NextToSource do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'commander_deck') }
  let(:binder) { create(:collection, user: user) }

  def printing(oracle_id = SecureRandom.uuid) = create(:magic_card, scryfall_oracle_id: oracle_id)

  def plan(card)
    create(:collection_magic_card, collection: deck, magic_card: card, quantity: 0, staged: true, staged_quantity: 1)
  end

  def own(card, collection: binder)
    create(:collection_magic_card, collection: collection, magic_card: card, quantity: 1)
  end

  def next_card(after: nil) = described_class.call(deck: deck, user: user, after: after)

  it 'goes through the planned cards the user has, in any printing, once each' do
    first = plan(printing)
    plan(printing) # not owned
    last = plan(printing)
    [first, last].each { |row| own(printing(row.magic_card.scryfall_oracle_id)) }

    expect(next_card).to eq(first)
    expect(next_card(after: first.id)).to eq(last)
    expect(next_card(after: last.id)).to be_nil
  end

  it 'passes over cards that already have a source' do
    row = plan(printing)
    own(row.magic_card)
    row.update!(source_collection_id: binder.id)

    expect(next_card).to be_nil
  end

  it "doesn't count someone else's copies" do
    own(plan(printing).magic_card, collection: create(:collection, user: create(:user)))

    expect(next_card).to be_nil
  end
end
