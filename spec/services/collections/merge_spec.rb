require 'rails_helper'

RSpec.describe Collections::Merge do
  let(:user) { create(:user) }
  let(:kept) { create(:collection, user: user, name: 'Main Binder') }
  let(:absorbed) { create(:collection, user: user, name: 'Shoebox') }
  let(:card) { create(:magic_card, normal_price: 5.0, foil_price: 10.0) }
  let(:other_card) { create(:magic_card, normal_price: 2.0, foil_price: 3.0) }

  def merge
    described_class.call(kept_id: kept.id, absorbed_id: absorbed.id, user: user)
  end

  def add(collection, magic_card, **attributes)
    create(:collection_magic_card, collection: collection, magic_card: magic_card, **attributes)
  end

  it 'adds up a printing both hold on one row' do
    row = add(kept, card, quantity: 2, foil_quantity: 1, trade_quantity: 1)
    add(absorbed, card, quantity: 3, proxy_quantity: 4, trade_quantity: 2)

    expect(merge[:success]).to be(true)

    expect(kept.collection_magic_cards.sole).to have_attributes(
      id: row.id, quantity: 5, foil_quantity: 1, proxy_quantity: 4, trade_quantity: 3
    )
  end

  it 'puts foils on the same row as the regular copies of that printing' do
    row = add(kept, card, quantity: 2, foil_quantity: 0)
    add(absorbed, card, quantity: 0, foil_quantity: 1)

    merge

    expect(kept.collection_magic_cards.sole).to have_attributes(id: row.id, quantity: 2, foil_quantity: 1)
  end

  it 'moves a printing only the absorbed collection holds, and deletes the collection' do
    row = add(absorbed, other_card, quantity: 3)

    merge

    expect(row.reload.collection_id).to eq(kept.id)
    expect(Collection.find_by(id: absorbed.id)).to be_nil
  end

  it 'recalculates the totals of the one that stays' do
    add(kept, card, quantity: 1)
    add(absorbed, card, quantity: 1, foil_quantity: 1)
    add(absorbed, other_card, quantity: 2)

    merge

    expect(kept.reload).to have_attributes(total_quantity: 4, total_foil_quantity: 1, total_value: 24.0)
  end

  it 'does not count a needed row as copies held' do
    add(kept, card, quantity: 1)
    needed = add(absorbed, card, quantity: 2, needed: true)

    merge

    expect(needed.reload).to have_attributes(collection_id: kept.id, quantity: 2, needed: true)
    expect(kept.reload.total_quantity).to eq(1)
  end

  it 'points trade items at the row their copies ended up on' do
    row = add(kept, card)
    gone = add(absorbed, card)
    item = create(:trade_item, magic_card: card, collection_magic_card: gone)

    merge

    expect(item.reload.collection_magic_card_id).to eq(row.id)
  end

  it 'keeps deck builder cards staged from the absorbed collection sourced' do
    deck = create(:collection, user: user, collection_type: 'commander_deck')
    add(absorbed, card)
    staged = add(deck, card, quantity: 0, staged: true, staged_quantity: 1, source_collection_id: absorbed.id)

    merge

    expect(staged.reload.source_collection_id).to eq(kept.id)
  end

  it 'moves price alerts, dropping one the kept collection already has' do
    create(:price_alert, :movement_rule, user: user, collection: kept)
    duplicate = create(:price_alert, :movement_rule, user: user, collection: absorbed)
    moving = create(:price_alert, :movement_rule, user: user, collection: absorbed, window: 'weekly')

    merge

    expect(moving.reload.collection_id).to eq(kept.id)
    expect(PriceAlert.find_by(id: duplicate.id)).to be_nil
  end

  it 'adds the value histories together' do
    kept.update!(collection_history: { '2026-01-02' => 10.0 })
    absorbed.update!(collection_history: { '2026-01-01' => 1.0, '2026-01-02' => 5.0 })

    merge

    expect(kept.reload.collection_history).to eq('2026-01-01' => 1.0, '2026-01-02' => 15.0)
  end

  it "takes the absorbed collection's cover only when it has none" do
    absorbed.update!(cover_card: card)

    merge

    expect(kept.reload.cover_card_id).to eq(card.id)
  end

  describe 'refusals' do
    it 'will not merge a collection into itself' do
      result = described_class.call(kept_id: kept.id, absorbed_id: kept.id, user: user)

      expect(result[:success]).to be(false)
      expect(Collection.exists?(kept.id)).to be(true)
    end

    it 'will not merge a deck' do
      absorbed.update!(collection_type: 'commander_deck')

      expect(merge[:success]).to be(false)
      expect(Collection.exists?(absorbed.id)).to be(true)
    end

    it "will not touch somebody else's collection" do
      absorbed.update!(user: create(:user))

      expect(merge[:success]).to be(false)
      expect(Collection.exists?(absorbed.id)).to be(true)
    end
  end
end
