require 'rails_helper'

RSpec.describe IngestSetCards, type: :job do
  let(:boxset) { create(:boxset, code: 'TST') }
  let(:set) { { 'code' => 'TST', 'name' => 'Test Set', 'releaseDate' => '2026-01-01', 'type' => 'expansion' } }
  let(:images) do
    { small: 'https://img/s.jpg', normal: 'https://img/n.jpg', large: 'https://img/l.jpg', art_crop: 'https://img/a.jpg' }
  end

  def card_data(uuid, name)
    {
      'name' => name,
      'type' => 'Creature',
      'uuid' => uuid,
      'number' => '1',
      'availability' => ['paper'],
      'identifiers' => { 'scryfallId' => SecureRandom.uuid, 'scryfallOracleId' => SecureRandom.uuid },
      'rarity' => 'common',
      'manaValue' => 2,
      'manaCost' => '{1}{R}',
      'leadershipSkills' => { 'commander' => false, 'brawl' => false, 'oathbreaker' => false }
    }
  end

  let(:cards) { [card_data('uuid-a', 'Card A'), card_data('uuid-b', 'Card B')] }

  def ingest(cards, build_date: '2026-12-01', **)
    file = { meta: { date: build_date, version: '5.2.2' }, data: { cards:, tokens: [] } }.to_json
    allow(URI).to receive(:open).and_return(StringIO.new(file))

    described_class.new.perform(set, **)
  end

  before do
    boxset
    allow(Scryfall::ImageFetcher).to receive(:call).and_return(images)
  end

  it 'ingests every card and records the digest on a first run' do
    ingest(cards)

    expect(MagicCard.where(boxset:).pluck(:card_uuid)).to contain_exactly('uuid-a', 'uuid-b')
    expect(boxset.reload.source_digest).to be_present
  end

  context 'when the set has been ingested before' do
    before { ingest(cards) }

    it 'skips the cards when only the build date has changed' do
      allow(CardIngestion::CardCreator).to receive(:call).and_call_original
      allow(CardIngestion::AttributeCreator).to receive(:call).and_call_original

      expect { ingest(cards, build_date: '2026-12-08') }.not_to have_enqueued_job(ProfileCardRolesJob)
      expect(CardIngestion::CardCreator).not_to have_received(:call)
      expect(CardIngestion::AttributeCreator).not_to have_received(:call)
    end

    it 'ingests the set whole when a card has changed' do
      changed = [cards.first.merge('name' => 'Card A, Errata'), cards.last]

      ingest(changed)

      expect(MagicCard.find_by(card_uuid: 'uuid-a').name).to eq('Card A, Errata')
    end

    it 'ingests the set whole when forced' do
      allow(CardIngestion::AttributeCreator).to receive(:call).and_call_original

      ingest(cards, force: true)

      expect(CardIngestion::AttributeCreator).to have_received(:call).twice
    end

    it 'still refreshes images for the cards that are due, and only those' do
      MagicCard.find_by(card_uuid: 'uuid-b').update!(image_updated_at: 91.days.ago)
      allow(CardIngestion::CardCreator).to receive(:call).and_call_original

      ingest(cards)

      expect(CardIngestion::CardCreator).to have_received(:call).once
      expect(MagicCard.find_by(card_uuid: 'uuid-b').image_updated_at).to be > 1.minute.ago
    end
  end

  describe 'CardIngestion::CardCreator.needing_images' do
    let(:fresh) do
      { image_large: 'l', image_medium: 'm', image_small: 's', art_crop: 'a', image_updated_at: 1.day.ago }
    end

    it 'matches what CardCreator would refresh' do
      ok = create(:magic_card, boxset:, **fresh)
      missing = create(:magic_card, boxset:, **fresh, art_crop: nil)
      stale = create(:magic_card, boxset:, **fresh, image_updated_at: 91.days.ago)
      errored = create(:magic_card, boxset:, **fresh, image_small: CardIngestion::CardCreator::ERROR_IMAGE_URL)

      due = CardIngestion::CardCreator.needing_images(boxset.magic_cards)

      expect(due).to contain_exactly(missing, stale, errored)
      expect(due).not_to include(ok)
    end
  end
end
