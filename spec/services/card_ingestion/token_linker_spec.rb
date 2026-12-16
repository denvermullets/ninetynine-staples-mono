require 'rails_helper'

RSpec.describe CardIngestion::TokenLinker, type: :service do
  let!(:angel) { create(:magic_card, name: 'Angel', is_token: true, card_uuid: 'angel-uuid') }
  let!(:treasure) { create(:magic_card, name: 'Treasure', is_token: true, card_uuid: 'treasure-uuid') }

  def links
    CardToken.pluck(:token_id, :card_name)
  end

  it "links the cards a token's reverseRelated names" do
    described_class.call(cards: [], tokens: [{ 'uuid' => 'angel-uuid',
                                               'relatedCards' => { 'reverseRelated' => ['Entreat the Angels',
                                                                                        'Court of Grace'] } }])

    expect(links).to contain_exactly([angel.id, 'Entreat the Angels'], [angel.id, 'Court of Grace'])
  end

  it 'links a card to the token uuids it lists, which the token side can leave out' do
    described_class.call(cards: [{ 'name' => 'Sublime Epiphany', 'relatedCards' => { 'tokens' => ['treasure-uuid'] } }],
                         tokens: [{ 'uuid' => 'treasure-uuid', 'relatedCards' => { 'reverseRelated' => [] } }])

    expect(links).to eq([[treasure.id, 'Sublime Epiphany']])
  end

  it 'skips a token uuid with no token row yet' do
    described_class.call(cards: [{ 'name' => 'Ghost Maker', 'relatedCards' => { 'tokens' => ['missing-uuid'] } }],
                         tokens: [])

    expect(CardToken.count).to eq(0)
  end

  it 'does not link to a non-token printing that shares the uuid lookup' do
    create(:magic_card, name: 'Not a token', card_uuid: 'card-uuid')

    cards = [{ 'name' => 'Something', 'relatedCards' => { 'tokens' => ['card-uuid'] } }]
    described_class.call(cards:, tokens: [])

    expect(CardToken.count).to eq(0)
  end

  it 'reads a set file, leaving out printings that are not on paper' do
    data = {
      'cards' => [
        { 'name' => 'Court of Grace', 'availability' => ['paper'], 'relatedCards' => { 'tokens' => ['angel-uuid'] } },
        { 'name' => 'Arena Only', 'availability' => ['arena'], 'relatedCards' => { 'tokens' => ['angel-uuid'] } }
      ],
      'tokens' => [{ 'uuid' => 'treasure-uuid', 'availability' => ['mtgo'],
                     'relatedCards' => { 'reverseRelated' => ['Smothering Tithe'] } }]
    }

    described_class.from_set(data)

    expect(links).to eq([[angel.id, 'Court of Grace']])
  end

  it 'is safe to run again over the same file' do
    tokens = [{ 'uuid' => 'angel-uuid', 'relatedCards' => { 'reverseRelated' => ['Court of Grace'] } }]
    cards = [{ 'name' => 'Court of Grace', 'relatedCards' => { 'tokens' => ['angel-uuid'] } }]

    2.times { described_class.call(cards:, tokens:) }

    expect(links).to eq([[angel.id, 'Court of Grace']])
  end
end
