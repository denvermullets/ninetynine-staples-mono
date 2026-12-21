require 'rails_helper'

# What each way of changing a collection leaves in its change log.
RSpec.describe CollectionChange do
  let(:user) { create(:user) }
  let!(:binder) { create(:collection, user: user, name: 'Binder') }
  let!(:deck) { create(:collection, user: user, name: 'Goblins', collection_type: 'commander_deck') }
  let(:card) { create(:magic_card, name: 'Sol Ring', card_uuid: SecureRandom.uuid) }

  def add(collection, magic_card = card, **attributes)
    create(:collection_magic_card, collection: collection, magic_card: magic_card, card_uuid: magic_card.card_uuid,
                                   **attributes)
  end

  # the lines the block adds to this collection's log
  def logged(collection)
    last_id = described_class.maximum(:id).to_i
    yield
    collection.collection_changes.where('id > ?', last_id).order(:id).to_a
  end

  def adjust(quantity:, foil_quantity: 0)
    CollectionRecord::CreateOrUpdate.call(params: { collection_id: binder.id, magic_card_id: card.id,
                                                    card_uuid: card.card_uuid, quantity:, foil_quantity: })
  end

  describe 'adjusting a card' do
    it 'logs it going in, changing and coming out' do
      changes = logged(binder) do
        adjust(quantity: 2)
        adjust(quantity: 1, foil_quantity: 1)
        adjust(quantity: 0)
      end

      expect(changes.map(&:action)).to eq(%w[added changed removed])
      expect(changes.map(&:card_name).uniq).to eq(['Sol Ring'])
      expect(changes.map { |change| change.details['copies'] }).to eq(
        [{ 'regular' => [0, 2] }, { 'regular' => [2, 1], 'foil' => [0, 1] }, { 'regular' => [1, 0], 'foil' => [1, 0] }]
      )
    end

    it 'logs nothing when nothing changed' do
      add(binder, quantity: 2)

      expect(logged(binder) { adjust(quantity: 2) }).to be_empty
    end

    it 'does not log a change that was rolled back' do
      changes = logged(binder) do
        described_class.transaction do
          adjust(quantity: 2)
          raise ActiveRecord::Rollback
        end
      end

      expect(changes).to be_empty
    end
  end

  it 'logs copies marked for trade, but not the marks that leave with their copies' do
    row = add(binder, quantity: 3)

    changes = logged(binder) do
      CollectionRecord::UpdateTrade.call(collection_magic_card: row, trade_quantity: 3, trade_foil_quantity: 0)
      row.update!(quantity: 1)
    end

    expect(changes.map(&:details)).to eq(
      [{ 'trade' => { 'regular' => [0, 3] } }, { 'copies' => { 'regular' => [3, 1] } }]
    )
  end

  it 'names the other collection on both sides of a transfer' do
    add(binder, quantity: 2)
    transfer = lambda do
      CollectionRecord::Transfer.call(params: { magic_card_id: card.id, from_collection_id: binder.id,
                                                to_collection_id: deck.id, quantity: 2 })
    end

    to = nil
    from = logged(binder) { to = logged(deck, &transfer) }

    expect(from.sole).to have_attributes(action: 'removed', reason: 'transfer', related_name: 'Goblins')
    expect(to.sole).to have_attributes(action: 'added', reason: 'transfer', related_name: 'Binder')
  end

  describe 'the deck builder' do
    it 'logs a staged card once, with its source' do
      add(binder, quantity: 1)

      changes = logged(deck) do
        DeckBuilder::AddCard.call(deck: deck, magic_card_id: card.id, source_collection_id: binder.id)
      end

      expect(changes.sole).to have_attributes(
        action: 'added', related_name: 'Binder',
        details: { 'copies' => { 'regular' => [0, 1] }, 'status' => [nil, 'staged'] }
      )
    end

    it 'logs finalizing on the deck and on the source' do
      add(binder, quantity: 3)
      DeckBuilder::AddCard.call(deck: deck, magic_card_id: card.id, source_collection_id: binder.id)

      to = nil
      from = logged(binder) { to = logged(deck) { DeckBuilder::Finalize.call(deck: deck) } }

      expect(to.sole).to have_attributes(action: 'changed', reason: 'finalize', related_name: 'Binder',
                                         details: { 'status' => %w[staged owned] })
      expect(from.sole).to have_attributes(action: 'changed', reason: 'finalize', related_name: 'Goblins',
                                           details: { 'copies' => { 'regular' => [3, 2] } })
    end

    it 'logs a printing swap, a new source and a new commander' do
      old = create(:magic_card, name: 'Sol Ring', scryfall_oracle_id: 'ring', card_number: '1')
      new = create(:magic_card, name: 'Sol Ring', scryfall_oracle_id: 'ring', card_number: '2')
      add(binder, new)
      row = DeckBuilder::AddCard.call(deck: deck, magic_card_id: old.id)[:card]

      changes = logged(deck) do
        DeckBuilder::SwapPrinting.call(deck: deck, collection_magic_card_id: row.id, new_magic_card_id: new.id)
        DeckBuilder::SwapSource.call(deck: deck, collection_magic_card_id: row.id, new_source_collection_id: binder.id)
        row.reload.update!(board_type: 'commander')
      end

      expect(changes.map(&:details)).to eq(
        [{ 'printing' => ["#{old.boxset.code} #1", "#{new.boxset.code} #2"] },
         { 'source' => [nil, 'Binder'] }, { 'board' => %w[mainboard commander] }]
      )
    end
  end

  it 'logs every card a merge brings in, and keeps the name of the collection that is gone' do
    absorbed = create(:collection, user: user, name: 'Shoebox')
    add(binder, quantity: 1)
    add(absorbed, quantity: 2)
    add(absorbed, create(:magic_card, name: 'Mox Opal'), quantity: 4)

    changes = logged(binder) do
      Collections::Merge.call(kept_id: binder.id, absorbed_id: absorbed.id, user: user)
    end

    expect(changes.map { |c| [c.action, c.card_name, c.details['copies']] }).to eq(
      [['changed', 'Sol Ring', { 'regular' => [1, 3] }], ['added', 'Mox Opal', { 'regular' => [0, 4] }]]
    )
    expect(changes).to all(have_attributes(reason: 'merge', related_name: 'Shoebox', related_collection_id: nil))
  end

  it 'puts the rows of one CSV import in one batch, though each is its own job' do
    other = create(:magic_card, name: 'Mox Opal', card_uuid: SecureRandom.uuid)
    MagicCardIdentifier.create!(magic_card: card, scryfall_id: 'a')
    MagicCardIdentifier.create!(magic_card: other, scryfall_id: 'b')

    changes = logged(binder) do
      perform_enqueued_jobs do
        CollectionImporter::CsvParser.call(csv_data: "Scryfall ID,Quantity\na,1\nb,2\n", collection: binder, user: user)
      end
    end

    expect(changes.map(&:card_name)).to contain_exactly('Sol Ring', 'Mox Opal')
    expect(changes.map(&:reason).uniq).to eq(['import'])
    expect(changes.map(&:batch_id).uniq.size).to eq(1)
  end

  describe 'the collection itself' do
    it 'logs edits and tags, but not totals' do
      tag = Tag.create!(name: 'Budget', color: '#ffffff')

      changes = logged(deck) do
        deck.update!(name: 'Goblin Deck', tag_ids: [tag.id])
        deck.update!(tag_ids: [], total_value: 50)
      end

      expect(changes.map { |c| [c.action, c.details] }).to contain_exactly(
        ['tagged', { 'tag' => 'Budget' }], ['edited', { 'name' => ['Goblins', 'Goblin Deck'] }],
        ['untagged', { 'tag' => 'Budget' }]
      )
    end

    it 'logs being created, and takes its log with it when deleted' do
      expect(deck.collection_changes.sole.action).to eq('created')

      expect { deck.destroy! }.to change(described_class, :count).by(-1)
    end
  end

  it 'keeps the line when the card is deleted from the catalog' do
    add(binder)
    card.destroy!

    expect(binder.collection_changes.order(:id).last).to have_attributes(action: 'removed', card_name: 'Sol Ring',
                                                                         magic_card_id: nil)
  end
end
