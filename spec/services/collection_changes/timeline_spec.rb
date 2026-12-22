require 'rails_helper'

RSpec.describe CollectionChanges::Timeline do
  let(:collection) { create(:collection) }
  let(:timeline) { described_class.new(collection: collection) }

  before { CollectionChange.where(collection_id: collection.id).delete_all }

  def log(batch_id, count)
    Array.new(count) { |n| CollectionChange.create!(collection:, batch_id:, action: 'added', card_name: "Card #{n}") }
  end

  it 'lists batches newest first, with only the first changes of a long one' do
    long, short = Array.new(2) { SecureRandom.uuid }
    log(long, described_class::PREVIEW + 3)
    log(short, 1)

    entries = timeline.entries(timeline.batches)

    expect(timeline.count).to eq(2)
    expect(entries.map(&:batch_id)).to eq([short, long])
    expect(entries.last).to have_attributes(size: described_class::PREVIEW + 3, hidden: 3)
    expect(entries.last.changes.map(&:card_name)).to eq(Array.new(described_class::PREVIEW) { |n| "Card #{n}" })
  end

  it 'leaves out other collections' do
    create(:collection)

    expect(timeline.count).to eq(0)
  end
end
