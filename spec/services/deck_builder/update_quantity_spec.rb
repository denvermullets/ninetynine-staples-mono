require 'rails_helper'

RSpec.describe DeckBuilder::UpdateQuantity, type: :service do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'deck') }
  let(:binder) { create(:collection, user: user) }
  let(:magic_card) { create(:magic_card) }

  def deck_row(**attrs)
    create(:collection_magic_card, collection: deck, magic_card: magic_card,
                                   quantity: 0, foil_quantity: 0, **attrs)
  end

  def update(card, **quantities)
    described_class.call(deck: deck, card_id: card.id, quantities: quantities)
  end

  def held(card) = card.reload.display_quantity_breakdown

  context 'with a card staged from a collection' do
    let!(:source) do
      create(:collection_magic_card, collection: binder, magic_card: magic_card,
                                     quantity: 4, foil_quantity: 2, proxy_quantity: 1)
    end
    let!(:card) { deck_row(staged: true, source_collection_id: binder.id, staged_quantity: 1) }

    it 'sets each finish' do
      expect(update(card, regular: 4, foil: 1, proxy: 1)).to include(success: true)
      expect(held(card)).to eq(regular: 4, foil: 1, proxy: 1)
    end

    it 'refuses more than the source has, without covering one finish with another' do
      expect(update(card, regular: 5)).to eq(success: false, error: 'Only 4 regular available')
      expect(update(card, foil: 3)).to eq(success: false, error: 'Only 2 foil available')
      expect(held(card)).to eq(regular: 1)
    end

    it 'refuses when the source is gone, but still lets the row be removed' do
      source.destroy!

      expect(update(card, regular: 2)).to eq(success: false, error: 'Source collection card not found')
      expect(update(card, regular: 0)).to include(success: true, removed: true)
    end
  end

  context 'with a planned card' do
    let!(:card) { deck_row(staged: true, staged_quantity: 0, staged_proxy_quantity: 1) }

    it 'takes a proxy from 1 to 2 without adding a regular copy' do
      update(card, regular: 0, foil: 0, proxy: 2, proxy_foil: 0)
      expect(held(card)).to eq(proxy: 2)
    end

    it 'has no source to run out of' do
      update(card, regular: 30)
      expect(held(card)).to eq(regular: 30)
    end

    it 'refuses negative quantities' do
      expect(update(card, regular: -1)).to eq(success: false, error: 'Quantities cannot be negative')
    end
  end

  context 'with a needed card' do
    let!(:card) { deck_row(needed: true, quantity: 1) }

    it 'sets each finish' do
      update(card, regular: 2, proxy_foil: 1)
      expect(held(card)).to eq(regular: 2, proxy_foil: 1)
    end

    it 'removes only that row when everything is zero' do
      owned = deck_row(quantity: 2, card_uuid: card.card_uuid)

      expect(update(card, regular: 0)).to include(success: true, removed: true)
      expect(CollectionMagicCard.exists?(card.id)).to be false
      expect(owned.reload.quantity).to eq(2)
    end
  end

  context 'with a finalized card' do
    let!(:card) { deck_row(quantity: 2) }

    it 'sets each finish and brings the deck totals along' do
      expect(update(card, regular: 4, foil: 1)).to include(success: true)
      expect(held(card)).to eq(regular: 4, foil: 1)
      expect(deck.reload).to have_attributes(total_quantity: 4, total_foil_quantity: 1)
    end

    it 'removes the row when everything is zero' do
      expect(update(card, regular: 0)).to include(success: true, removed: true)
      expect(CollectionMagicCard.exists?(card.id)).to be false
    end
  end

  it 'returns an error when the card is not in the deck' do
    result = described_class.call(deck: deck, card_id: -1, quantities: { regular: 1 })
    expect(result).to eq(success: false, error: 'Card not found')
  end
end
