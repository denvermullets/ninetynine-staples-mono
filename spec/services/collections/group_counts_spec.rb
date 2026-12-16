require 'rails_helper'

RSpec.describe Collections::GroupCounts, type: :service do
  def with_colors(card, *names)
    names.each { |name| MagicCardColor.create!(magic_card: card, color: Color.find_or_create_by!(name: name)) }
    card
  end

  let(:boxset) { create(:boxset) }

  describe 'grouping by rarity' do
    before do
      create_list(:magic_card, 2, boxset: boxset, rarity: 'common')
      create(:magic_card, boxset: boxset, rarity: 'mythic')
      create(:magic_card, boxset: boxset, rarity: 'rare')
      create(:magic_card, boxset: boxset, rarity: nil)
    end

    it 'counts each rarity with GroupCards labels, in GroupCards order' do
      result = described_class.call(cards: boxset.magic_cards, grouping: 'rarity')

      expect(result).to eq('Mythic' => 1, 'Rare' => 1, 'Common' => 2, 'Unknown' => 1)
      expect(result.keys).to eq(%w[Mythic Rare Common Unknown])
    end

    it 'matches the groups GroupCards builds from the same cards' do
      grouped = Collections::GroupCards.call(cards: boxset.magic_cards.to_a, grouping: 'rarity')

      counts = described_class.call(cards: boxset.magic_cards, grouping: 'rarity')

      expect(counts).to eq(grouped.transform_values(&:size))
    end

    it 'respects the relation it is given' do
      cards = boxset.magic_cards.where(rarity: 'common')

      expect(described_class.call(cards: cards, grouping: 'rarity')).to eq('Common' => 2)
    end

    it 'ignores an order on the relation' do
      cards = boxset.magic_cards.order(:card_number)

      expect(described_class.call(cards: cards, grouping: 'rarity').values.sum).to eq(5)
    end
  end

  describe 'grouping by color' do
    let!(:white) { with_colors(create(:magic_card, boxset: boxset), 'W') }
    let!(:blue) { with_colors(create(:magic_card, boxset: boxset), 'U') }
    let!(:second_blue) { with_colors(create(:magic_card, boxset: boxset), 'U') }
    let!(:gold) { with_colors(create(:magic_card, boxset: boxset), 'W', 'B') }
    let!(:colorless) { create(:magic_card, boxset: boxset) }

    it 'counts colors, Colorless and Multicolor in GroupCards order' do
      result = described_class.call(cards: boxset.magic_cards, grouping: 'color')

      expect(result).to eq('White' => 1, 'Blue' => 2, 'Colorless' => 1, 'Multicolor' => 1)
      expect(result.keys).to eq(%w[White Blue Colorless Multicolor])
    end

    it 'matches the groups GroupCards builds from the same cards' do
      cards = boxset.magic_cards.preload(:colors).to_a
      grouped = Collections::GroupCards.call(cards: cards, grouping: 'color')

      counts = described_class.call(cards: boxset.magic_cards, grouping: 'color')

      expect(counts).to eq(grouped.transform_values(&:size))
    end

    it 'respects filters already on the relation' do
      boxset.magic_cards.where.not(id: white.id).update_all(rarity: 'common')
      cards = CollectionQuery::Filter.call(cards: boxset.magic_cards, rarities: ['rare'])

      expect(described_class.call(cards: cards, grouping: 'color')).to eq('White' => 1)
    end

    it 'counts a card once however many colors it has' do
      expect(described_class.call(cards: boxset.magic_cards, grouping: 'color').values.sum).to eq(5)
    end
  end

  it 'returns nothing for a grouping with no SQL definition' do
    create(:magic_card, boxset: boxset)

    expect(described_class.call(cards: boxset.magic_cards, grouping: 'none')).to eq({})
  end

  describe '.within' do
    it 'narrows to one rarity group' do
      rare = create(:magic_card, boxset: boxset, rarity: 'rare')
      create(:magic_card, boxset: boxset, rarity: 'common')

      expect(described_class.within(cards: boxset.magic_cards, grouping: 'rarity', group: 'Rare')).to eq([rare])
    end

    it 'finds the Unknown rarity group' do
      unknown = create(:magic_card, boxset: boxset, rarity: nil)

      expect(described_class.within(cards: boxset.magic_cards, grouping: 'rarity', group: 'Unknown')).to eq([unknown])
    end

    it 'narrows to Multicolor, Colorless and a single color' do
      gold = with_colors(create(:magic_card, boxset: boxset), 'R', 'G')
      red = with_colors(create(:magic_card, boxset: boxset), 'R')
      plain = create(:magic_card, boxset: boxset)
      within = ->(group) { described_class.within(cards: boxset.magic_cards, grouping: 'color', group: group) }

      expect(within.call('Multicolor')).to eq([gold])
      expect(within.call('Red')).to eq([red])
      expect(within.call('Colorless')).to eq([plain])
    end
  end
end
