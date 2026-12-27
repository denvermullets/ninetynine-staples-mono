require 'rails_helper'

# How the deck builder's services treat a digital deck: cards go in as planned rows whatever button was used,
# and nothing leaves a collection.
RSpec.describe 'DeckBuilder on a digital deck', type: :service do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'digital_deck') }
  let(:binder) { create(:collection, user: user, name: 'Binder') }
  let(:card) { create(:magic_card, name: 'Sol Ring', normal_price: 2, foil_price: 9) }
  let!(:owned) { create(:collection_magic_card, collection: binder, magic_card: card, quantity: 1) }

  def add_from_binder(card_type: 'regular', quantity: 1)
    DeckBuilder::AddCard.call(deck: deck, magic_card_id: card.id, source_collection_id: binder.id,
                              card_type: card_type, quantity: quantity)
  end

  def add_new(card_type)
    DeckBuilder::AddNewCard.call(deck: deck, magic_card_id: card.id, card_type: card_type)
  end

  it 'adds a card found in a collection without reserving that copy' do
    expect(add_from_binder(quantity: 4)).to include(success: true)

    expect(deck.collection_magic_cards.sole).to have_attributes(source_collection_id: nil, staged_quantity: 4)
    expect(DeckBuilder::StagedQuantities.calculate_available(source: owned)[:regular]).to eq(1)
  end

  it 'adds a new card as planned rather than owned' do
    expect(add_new('foil')).to include(success: true, card_name: 'Sol Ring')

    expect(deck.collection_magic_cards.sole).to be_planned_only.and have_attributes(staged_foil_quantity: 1)
    expect(deck.reload.total_value).to eq(0)
  end

  it 'takes a proxy as the finish it stands in for' do
    add_new('proxy')
    add_new('foil_proxy')
    add_from_binder(card_type: 'proxy_foil')

    expect(deck.collection_magic_cards.sole).to have_attributes(
      staged_quantity: 1, staged_foil_quantity: 2, staged_proxy_quantity: 0, staged_proxy_foil_quantity: 0
    )
  end

  it 'cannot be finalized or pointed at a source' do
    row = add_new('regular')[:card]
    swap = DeckBuilder::SwapSource.call(deck: deck, collection_magic_card_id: row.id,
                                        new_source_collection_id: binder.id)

    expect(swap).to include(success: false)
    expect(DeckBuilder::Finalize.call(deck: deck)).to include(success: false)
    expect(owned.reload.quantity).to eq(1)
  end

  it 'cannot be the destination of a transfer' do
    result = CollectionRecord::Transfer.call(params: {
                                               magic_card_id: card.id, card_uuid: owned.card_uuid, quantity: 1,
                                               from_collection_id: binder.id, to_collection_id: deck.id
                                             })

    expect(result).to include(success: false)
    expect(owned.reload.quantity).to eq(1)
    expect(deck.collection_magic_cards).to be_empty
  end

  it 'marks search results already in the deck, wherever they were found' do
    add_from_binder
    results = DeckBuilder::Search.call(query: 'Sol Ring', user: user, deck: deck).results

    expect(results.pluck(:type)).to contain_exactly(:owned, :latest)
    expect(results).to all(include(already_in_deck: true))
    expect(results.pluck(:deck_card_planned).compact).to eq([false])
  end

  it 'totals its cards without calling them planned' do
    add_new('regular')
    stats = DeckBuilder::LoadCards.call(deck: deck, grouping: 'type', sort_by: 'name')[:stats]

    expect(stats).to include(total: 1, planned: 0, staged: 0, owned: 0, real_value: 2)
  end
end
