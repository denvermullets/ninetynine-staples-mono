require 'rails_helper'

RSpec.describe MergeCollectionsJob, type: :job do
  let(:user) { create(:user) }
  let(:kept) { create(:collection, user: user, name: 'Main Binder') }
  let(:absorbed) { create(:collection, user: user, name: 'Shoebox') }
  let(:stream) { "user_#{user.id}_notifications" }

  before do
    allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to)
    allow(Turbo::StreamsChannel).to receive(:broadcast_append_to)
  end

  it 'merges, then redraws the card that stayed with its new count' do
    create(:collection_magic_card, collection: absorbed, quantity: 7)

    described_class.new.perform(kept.id, absorbed.id, user.id)

    expect(Collection.exists?(absorbed.id)).to be(false)
    expect(Turbo::StreamsChannel).to have_received(:broadcast_replace_to).with(
      stream, target: "collection_card_#{kept.id}", html: a_string_including('7 cards', 'context-menu#merge')
    )
    expect(Turbo::StreamsChannel).to have_received(:broadcast_append_to).with(
      stream, target: 'toasts', html: a_string_including('Shoebox', 'Main Binder')
    )
  end

  it 'says so when a collection is already gone' do
    described_class.new.perform(kept.id, -1, user.id)

    expect(Turbo::StreamsChannel).not_to have_received(:broadcast_replace_to)
    expect(Turbo::StreamsChannel).to have_received(:broadcast_append_to).with(
      stream, target: 'toasts', html: a_string_including('no longer exists')
    )
  end
end
