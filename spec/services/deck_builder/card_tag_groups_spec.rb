require 'rails_helper'

RSpec.describe DeckBuilder::CardTagGroups, type: :service do
  let(:oracle_id) { SecureRandom.uuid }
  let(:user) { create(:user) }

  let(:removal) { create(:oracle_tag, slug: 'removal', label: 'removal') }
  let(:spot_removal) { create(:oracle_tag, slug: 'spot-removal', label: 'spot removal') }
  let(:removal_exile) { create(:oracle_tag, slug: 'removal-exile', label: 'removal exile') }

  before do
    OracleTagAncestor.insert_all([
                                   { ancestor_id: removal.id, descendant_id: spot_removal.id, depth: 1 },
                                   { ancestor_id: removal.id, descendant_id: removal_exile.id, depth: 1 }
                                 ])
    create(:card_oracle_tag, oracle_tag: spot_removal, scryfall_oracle_id: oracle_id)
    create(:card_oracle_tag, oracle_tag: removal_exile, scryfall_oracle_id: oracle_id)
  end

  def call(mode, user: nil, oracle_ids: [oracle_id])
    described_class.call(oracle_ids: oracle_ids, mode: mode, user: user)
  end

  it 'gives the card its own Scryfall tags in specific mode' do
    expect(call('specific')[oracle_id]).to contain_exactly('spot removal', 'removal exile')
  end

  it 'puts the card in a broad category once through its child tags' do
    expect(call('broad')[oracle_id]).to eq(['Removal'])
  end

  it 'gives every broad category the card matches' do
    create(:card_oracle_tag, oracle_tag: create(:oracle_tag, slug: 'lifegain'), scryfall_oracle_id: oracle_id)

    expect(call('broad')[oracle_id]).to contain_exactly('Removal', 'Lifegain')
  end

  it 'ignores tags outside the broad categories' do
    create(:card_oracle_tag, oracle_tag: create(:oracle_tag, slug: 'alliteration'), scryfall_oracle_id: oracle_id)

    expect(call('broad')[oracle_id]).to eq(['Removal'])
  end

  it 'leaves out hidden tags' do
    spot_removal.update!(disabled: true)

    expect(call('specific')[oracle_id]).to eq(['removal exile'])
  end

  it 'does not match a broad category whose tag is hidden' do
    removal.update!(disabled: true)

    expect(call('broad')).to be_empty
  end

  context 'with user tags' do
    let(:mine) { create(:oracle_tag, :user_created, slug: 'pet-card', label: 'pet card') }

    before do
      create(:card_oracle_tag, :by_user, oracle_tag: mine, scryfall_oracle_id: oracle_id, user: user)
      create(:card_oracle_tag, :by_user, oracle_tag: create(:oracle_tag, :user_created, label: 'theirs'),
                                         scryfall_oracle_id: oracle_id)
    end

    it 'gives only the viewer their own tags in mine mode' do
      expect(call('mine', user: user)[oracle_id]).to eq(['pet card'])
    end

    it 'keeps user tags out of the Scryfall groupings' do
      expect(call('specific')[oracle_id]).not_to include('pet card', 'theirs')
    end

    it 'gives nobody signed in no tags' do
      expect(call('mine')).to be_empty
    end
  end

  it 'has no key for an untagged card' do
    expect(call('specific', oracle_ids: [SecureRandom.uuid])).to be_empty
  end
end
