require 'rails_helper'

RSpec.describe DeckBuilder::LoadTokens, type: :service do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'commander_deck') }
  let(:old_set) { create(:boxset, release_date: '2010-01-01') }
  let(:new_set) { create(:boxset, release_date: '2024-01-01') }

  def token(name, boxset: new_set, **attrs)
    create(:magic_card, name:, boxset:, power: '1', toughness: '1', layout: 'token', is_token: true,
                        image_medium: "https://img/#{name}-#{boxset.code}.jpg", **attrs)
  end

  def add_to_deck(name)
    create(:collection_magic_card, collection: deck, magic_card: create(:magic_card, name:))
  end

  def link(token, *card_names)
    card_names.each { |card_name| CardToken.create!(token:, card_name:) }
  end

  it 'returns nothing for an empty deck' do
    expect(described_class.call(deck:)).to eq([])
  end

  it 'returns nothing when no deck card makes a token' do
    add_to_deck('Lightning Bolt')
    link(token('Angel'), 'Court of Grace')

    expect(described_class.call(deck:)).to eq([])
  end

  it 'lists each token a deck card makes, with the cards that make it' do
    add_to_deck('Court of Grace')
    add_to_deck('Entreat the Angels')
    angel = token('Angel', power: '4', toughness: '4')
    link(angel, 'Court of Grace', 'Entreat the Angels', 'Not In Deck')

    expect(described_class.call(deck:)).to eq([{ token: angel, sources: ['Court of Grace', 'Entreat the Angels'] }])
  end

  it 'matches deck card names regardless of case' do
    add_to_deck('Court of Grace')
    angel = token('Angel')
    link(angel, 'court of grace')

    expect(described_class.call(deck:).map { |e| e[:token] }).to eq([angel])
  end

  it 'folds reprints of the same token into one entry on the newest printing' do
    add_to_deck('Smothering Tithe')
    add_to_deck('Dockside Extortionist')
    old = token('Treasure', boxset: old_set, power: nil, toughness: nil, text: 'Sac: add one mana')
    fresh = token('Treasure', boxset: new_set, power: nil, toughness: nil, text: 'Sac: add one mana')
    link(old, 'Smothering Tithe')
    link(fresh, 'Dockside Extortionist')

    expect(described_class.call(deck:))
      .to eq([{ token: fresh, sources: ['Dockside Extortionist', 'Smothering Tithe'] }])
  end

  it 'keeps tokens that share a name but play differently apart' do
    add_to_deck('Card A')
    small = token('Soldier', power: '1', toughness: '1')
    big = token('Soldier', power: '2', toughness: '2')
    link(small, 'Card A')
    link(big, 'Card A')

    expect(described_class.call(deck:).map { |e| e[:token] }).to contain_exactly(small, big)
  end

  it 'puts emblems after tokens' do
    add_to_deck('Basri Ket')
    emblem = token('Basri Ket Emblem', power: nil, toughness: nil, layout: 'emblem')
    soldier = token('Soldier')
    link(emblem, 'Basri Ket')
    link(soldier, 'Basri Ket')

    expect(described_class.call(deck:).map { |e| e[:token] }).to eq([soldier, emblem])
  end
end
