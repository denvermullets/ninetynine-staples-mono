require 'rails_helper'

RSpec.describe CollectionChanges::PreviousPrintings do
  let(:collection) { create(:collection) }
  let(:old) { create(:magic_card, name: 'Sol Ring', card_number: '1') }
  let(:new) { create(:magic_card, name: 'Sol Ring', card_number: '2') }

  def swap(from)
    CollectionChange.new(collection:, magic_card: new, card_name: 'Sol Ring', action: 'changed',
                         details: { 'printing' => [from, "#{new.boxset.code} #2"] })
  end

  it 'finds the printing a swap replaced' do
    create(:magic_card, name: 'Mox Opal', card_number: '1', boxset: old.boxset)
    change = swap("#{old.boxset.code} #1")

    described_class.call(changes: [change])

    expect(change.previous_card).to eq(old)
  end

  it 'leaves out one that is not in the catalog, and changes that are not swaps' do
    gone = swap('GONE #9')
    unknown = swap(nil)
    added = CollectionChange.new(collection:, magic_card: new, card_name: 'Sol Ring', action: 'added')

    described_class.call(changes: [gone, unknown, added])

    expect([gone, unknown, added].map(&:previous_card)).to all(be_nil)
  end
end
