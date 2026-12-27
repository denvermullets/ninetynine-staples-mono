require 'rails_helper'

RSpec.describe DigitalDeck, type: :model do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'digital_deck') }
  let(:card) { create(:magic_card, normal_price: 5, foil_price: 12, can_be_commander: true) }

  def plan(attrs = {})
    create(:collection_magic_card,
           { collection: deck, magic_card: card, quantity: 0, staged: true, staged_quantity: 1 }.merge(attrs))
  end

  it 'is a deck, and never in build mode' do
    plan

    expect(Collection.decks).to include(deck)
    expect(deck).not_to be_in_build_mode
  end

  it 'refuses owned, needed and sourced rows' do
    binder = create(:collection, user: user)

    expect { plan(staged: false, quantity: 1) }.to raise_error(ActiveRecord::RecordInvalid)
    expect { plan(quantity: 1) }.to raise_error(ActiveRecord::RecordInvalid)
    expect { plan(needed: true) }.to raise_error(ActiveRecord::RecordInvalid)
    expect { plan(source_collection: binder) }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it 'counts and prices its cards without touching the totals' do
    plan(staged_quantity: 2, staged_foil_quantity: 1)
    Collections::UpdateTotals.call(collection: deck)

    expect(deck.listed_card_count).to eq(3)
    expect(deck.listed_value).to eq(22)
    expect(deck).to have_attributes(total_cards: 0, total_value: 0)
  end

  it 'turns a deck digital only while every card in it is planned' do
    plain = create(:collection, user: user, collection_type: 'commander_deck')
    row = create(:collection_magic_card, collection: plain, magic_card: card, quantity: 1)

    expect(plain.update(collection_type: 'digital_deck')).to be(false)

    row.update!(quantity: 0, staged: true, staged_quantity: 1)
    expect(plain.reload.update(collection_type: 'digital_deck')).to be(true)
  end

  it 'becomes an ordinary deck with its cards still planned' do
    plan

    expect(deck.update(collection_type: 'commander_deck')).to be(true)
    expect(deck).to be_in_build_mode
  end

  it 'plays as a commander deck once it has a commander' do
    row = plan
    expect(deck).not_to be_commander_format
    expect(Collection.commander_format).not_to include(deck)

    row.update!(board_type: 'commander')
    expect(deck).to be_commander_format
    expect(Collection.commander_format).to include(deck)
  end

  it 'has a detected bracket once it has a commander' do
    bracket = create(:bracket)
    expect(Decks::DetectedBrackets.call(collections: [deck])).to eq({})

    plan(board_type: 'commander')
    expect(Decks::DetectedBrackets.call(collections: [deck])).to eq(deck.id => bracket)
  end

  it 'is judged by the rules for the kind of deck it is' do
    create(:deck_rule, name: 'Commander size', rule_type: 'max_deck_size', value: 0, bracket: nil,
                       applies_to: 'commander_deck')
    names = -> { DeckRules::Evaluate.call(deck: deck)[:violations].pluck(:rule_name) }
    row = plan
    expect(names.call).to be_empty

    row.update!(board_type: 'commander')
    expect(names.call).to eq(['Commander size'])
  end

  it 'sits with the commander decks when the index is grouped by format' do
    commander = create(:collection, user: user, collection_type: 'commander_deck')
    groups = Decks::Grouping.call(decks: [deck, commander], by: 'format')

    expect(groups.map { |group| [group.label, group.decks] }).to eq([['Commander', [deck, commander]]])
  end

  it 'can be linked to a tracked deck' do
    expect(build(:tracked_deck, user: user, collection: deck)).to be_valid
  end

  it 'is left out of anything that works on owned cards' do
    binder = create(:collection, user: user)
    deck

    expect(user.ordered_physical_collections).to eq([binder])
    expect(user.collections.physical).to eq([binder])
    expect(CollectionStats::Scope.call(username: user.username, viewer: user)[:collections]).to eq([binder])
  end

  it 'keeps a collection with no type at all among the physical ones' do
    untyped = create(:collection, user: user, collection_type: nil)

    expect(user.collections.physical).to include(untyped)
  end

  it 'is not "building" on the decks index' do
    plan
    building = create(:collection, user: user, collection_type: 'deck', updated_at: 1.day.ago)
    create(:collection_magic_card, collection: building, magic_card: card, staged: true, staged_quantity: 1)

    expect(Decks::Listing.call(user: user, viewer: user, sort: 'building').decks).to eq([building, deck])
  end
end
