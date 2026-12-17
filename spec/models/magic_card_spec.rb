require 'rails_helper'

RSpec.describe MagicCard, type: :model do
  describe '#primary_type' do
    it 'returns Creature for a creature card' do
      card = build(:magic_card, card_type: 'Creature - Human Wizard')
      expect(card.primary_type).to eq('Creature')
    end

    it 'returns Instant for an instant card' do
      card = build(:magic_card, card_type: 'Instant')
      expect(card.primary_type).to eq('Instant')
    end

    it 'returns Enchantment for a legendary enchantment' do
      card = build(:magic_card, card_type: 'Legendary Enchantment')
      expect(card.primary_type).to eq('Enchantment')
    end

    it 'returns Creature for an artifact creature (Creature checked first)' do
      card = build(:magic_card, card_type: 'Artifact Creature - Golem')
      expect(card.primary_type).to eq('Creature')
    end

    it 'returns Land for a basic land' do
      card = build(:magic_card, card_type: 'Basic Land - Forest')
      expect(card.primary_type).to eq('Land')
    end

    it 'returns Planeswalker for a planeswalker card' do
      card = build(:magic_card, card_type: 'Legendary Planeswalker - Jace')
      expect(card.primary_type).to eq('Planeswalker')
    end

    it 'returns Sorcery for a sorcery card' do
      card = build(:magic_card, card_type: 'Sorcery')
      expect(card.primary_type).to eq('Sorcery')
    end

    it 'returns Battle for a battle card' do
      card = build(:magic_card, card_type: 'Battle - Siege')
      expect(card.primary_type).to eq('Battle')
    end

    it 'returns the first segment when no recognized type is found' do
      card = build(:magic_card, card_type: 'Tribal - Goblin')
      expect(card.primary_type).to eq('Tribal')
    end

    it 'returns nil when card_type is nil' do
      card = build(:magic_card, card_type: nil)
      expect(card.primary_type).to be_nil
    end
  end

  describe '#double_faced?' do
    it 'returns true when other_face_uuid is present' do
      card = build(:magic_card, other_face_uuid: 'some-uuid-value')
      expect(card.double_faced?).to be true
    end

    it 'returns false when other_face_uuid is nil' do
      card = build(:magic_card, other_face_uuid: nil)
      expect(card.double_faced?).to be false
    end

    it 'returns false when other_face_uuid is an empty string' do
      card = build(:magic_card, other_face_uuid: '')
      expect(card.double_faced?).to be false
    end
  end

  describe '#other_face' do
    it 'returns nil when other_face_uuid is not present' do
      card = build(:magic_card, other_face_uuid: nil)
      expect(card.other_face).to be_nil
    end

    it 'finds the other card when other_face_uuid is set' do
      front_face = create(:magic_card, card_uuid: 'front-uuid-123')
      back_face = create(:magic_card, card_uuid: 'back-uuid-456')
      front_face.update_column(:other_face_uuid, 'back-uuid-456')

      expect(front_face.other_face).to eq(back_face)
    end

    it 'returns nil when other_face_uuid does not match any card' do
      card = create(:magic_card)
      card.update_column(:other_face_uuid, 'nonexistent-uuid')

      expect(card.other_face).to be_nil
    end
  end

  describe '#display_price' do
    it 'returns normal_price when it is positive' do
      card = build(:magic_card, normal_price: 5.0, foil_price: 10.0)
      expect(card.display_price).to eq(5.0)
    end

    it 'falls back to foil_price when normal_price is zero' do
      card = build(:magic_card, normal_price: 0, foil_price: 10.0)
      expect(card.display_price).to eq(10.0)
    end

    it 'falls back to foil_price when normal_price is nil' do
      card = build(:magic_card, normal_price: nil, foil_price: 8.5)
      expect(card.display_price).to eq(8.5)
    end

    it 'returns 0.0 when both prices are nil' do
      card = build(:magic_card, normal_price: nil, foil_price: nil)
      expect(card.display_price).to eq(0.0)
    end
  end

  describe '#user_owned_copies' do
    it 'returns an empty array when user is nil' do
      card = build(:magic_card)
      expect(card.user_owned_copies(nil)).to eq([])
    end

    it 'returns non-staged, non-needed collection_magic_cards owned by the user' do
      user = create(:user)
      collection = create(:collection, user: user)
      card = create(:magic_card)
      owned_copy = create(:collection_magic_card,
                          magic_card: card,
                          collection: collection,
                          staged: false,
                          needed: false)

      result = card.user_owned_copies(user)
      expect(result).to include(owned_copy)
    end

    it 'excludes staged cards' do
      user = create(:user)
      collection = create(:collection, user: user)
      card = create(:magic_card)
      create(:collection_magic_card,
             magic_card: card,
             collection: collection,
             staged: true,
             needed: false)

      result = card.user_owned_copies(user)
      expect(result).to be_empty
    end

    it 'excludes needed cards' do
      user = create(:user)
      collection = create(:collection, user: user)
      card = create(:magic_card)
      create(:collection_magic_card,
             magic_card: card,
             collection: collection,
             staged: false,
             needed: true)

      result = card.user_owned_copies(user)
      expect(result).to be_empty
    end

    it 'excludes cards owned by a different user' do
      user = create(:user)
      other_user = create(:user)
      other_collection = create(:collection, user: other_user)
      card = create(:magic_card)
      create(:collection_magic_card,
             magic_card: card,
             collection: other_collection,
             staged: false,
             needed: false)

      result = card.user_owned_copies(user)
      expect(result).to be_empty
    end
  end

  describe '#other_printing_locations' do
    let(:oracle_id) { SecureRandom.uuid }
    let(:user) { create(:user) }
    let(:collection) { create(:collection, user: user) }
    let(:card) { create(:magic_card, scryfall_oracle_id: oracle_id) }

    it 'returns an empty relation when user is nil' do
      expect(card.other_printing_locations(nil)).to be_empty
    end

    it 'returns an empty relation when the card has no oracle id' do
      no_oracle = create(:magic_card, scryfall_oracle_id: nil)
      expect(no_oracle.other_printing_locations(user)).to be_empty
    end

    it 'includes another printing of the same card held by the user' do
      reprint = create(:magic_card, scryfall_oracle_id: oracle_id, boxset: create(:boxset))
      location = create(:collection_magic_card, magic_card: reprint, collection: collection)

      expect(card.other_printing_locations(user)).to include(location)
    end

    it 'excludes the printing being viewed' do
      create(:collection_magic_card, magic_card: card, collection: collection)

      expect(card.other_printing_locations(user)).to be_empty
    end

    it 'excludes printings held only by a different user' do
      reprint = create(:magic_card, scryfall_oracle_id: oracle_id, boxset: create(:boxset))
      other_collection = create(:collection, user: create(:user))
      create(:collection_magic_card, magic_card: reprint, collection: other_collection)

      expect(card.other_printing_locations(user)).to be_empty
    end

    it 'excludes cards with a different oracle id' do
      unrelated = create(:magic_card, scryfall_oracle_id: SecureRandom.uuid, boxset: create(:boxset))
      create(:collection_magic_card, magic_card: unrelated, collection: collection)

      expect(card.other_printing_locations(user)).to be_empty
    end

    it 'excludes back faces of double faced printings' do
      back_face = create(:magic_card, scryfall_oracle_id: oracle_id, card_side: 'b', boxset: create(:boxset))
      create(:collection_magic_card, magic_card: back_face, collection: collection)

      expect(card.other_printing_locations(user)).to be_empty
    end

    it 'orders newest printing first' do
      old_printing = create(:magic_card, scryfall_oracle_id: oracle_id,
                                         boxset: create(:boxset, release_date: '1998-10-12'))
      new_printing = create(:magic_card, scryfall_oracle_id: oracle_id,
                                         boxset: create(:boxset, release_date: '2018-12-07'))
      create(:collection_magic_card, magic_card: old_printing, collection: collection)
      create(:collection_magic_card, magic_card: new_printing, collection: collection)

      expect(card.other_printing_locations(user).map(&:magic_card_id)).to eq([new_printing.id, old_printing.id])
    end
  end

  describe 'want list helpers' do
    let(:user) { create(:user) }
    let(:oracle_id) { SecureRandom.uuid }
    let(:card) { create(:magic_card, scryfall_oracle_id: oracle_id) }
    let(:reprint) { create(:magic_card, scryfall_oracle_id: oracle_id, boxset: create(:boxset)) }

    it 'answers no without a user' do
      expect(card.wanted_by?(nil)).to be(false)
      expect(card.want_list_item_for(nil)).to be_nil
    end

    it 'is wanted through an any-printing row on another printing' do
      item = create(:want_list_item, user: user, magic_card: reprint)
      expect(card.wanted_by?(user)).to be(true)
      expect(card.want_list_item_for(user)).to eq(item)
    end

    it 'ignores other users' do
      create(:want_list_item, magic_card: card)
      expect(card.wanted_by?(user)).to be(false)
    end

    it 'prefers the row naming this exact printing' do
      create(:want_list_item, user: user, magic_card: reprint)
      exact = create(:want_list_item, :specific_printing, user: user, magic_card: card)
      expect(card.want_list_item_for(user)).to eq(exact)
    end

    it 'finds the exact-printing row from the back face' do
      card.update!(card_side: 'a', card_uuid: SecureRandom.uuid)
      back = create(:magic_card, scryfall_oracle_id: oracle_id, card_side: 'b', card_uuid: SecureRandom.uuid,
                                 other_face_uuid: card.card_uuid)
      create(:want_list_item, user: user, magic_card: reprint)
      exact = create(:want_list_item, :specific_printing, user: user, magic_card: card)
      expect(back.want_list_item_for(user)).to eq(exact)
    end
  end

  describe '#faces' do
    it 'is just the card for a single-faced card' do
      card = create(:magic_card, other_face_uuid: nil)
      expect(card.faces).to eq([card])
    end

    it 'lists every face front first, whichever face it is asked from' do
      front = create(:magic_card, card_side: 'a', face_name: 'Fire', card_uuid: SecureRandom.uuid)
      back = create(:magic_card, card_side: 'b', face_name: 'Ice', card_uuid: SecureRandom.uuid,
                                 other_face_uuid: front.card_uuid)
      front.update_column(:other_face_uuid, back.card_uuid)

      expect(front.faces).to eq([front, back])
      expect(back.faces).to eq([front, back])
    end

    it 'follows every uuid when other_face_uuid lists several faces' do
      melded = create(:magic_card, card_side: 'b', face_name: 'Brisela', card_uuid: SecureRandom.uuid)
      partner = create(:magic_card, card_side: 'a', face_name: 'Gisela', card_uuid: SecureRandom.uuid)
      piece = create(:magic_card, card_side: 'a', face_name: 'Bruna', card_uuid: SecureRandom.uuid,
                                  other_face_uuid: "#{melded.card_uuid},#{partner.card_uuid}")

      expect(piece.faces).to contain_exactly(piece, partner, melded)
      expect(piece.faces.last).to eq(melded)
    end

    it 'collapses faces that repeat the same name and text' do
      front = create(:magic_card, card_side: 'a', face_name: 'Sol Ring', text: 'Add {C}{C}.',
                                  card_uuid: SecureRandom.uuid)
      back = create(:magic_card, card_side: 'b', face_name: 'Sol Ring', text: 'Add {C}{C}.',
                                 card_uuid: SecureRandom.uuid)
      front.update_column(:other_face_uuid, back.card_uuid)

      expect(front.faces).to eq([front])
    end
  end

  describe '#front_face' do
    it 'is the card itself for a single-faced card or a front face' do
      card = create(:magic_card)
      expect(card.front_face).to eq(card)
    end

    it 'is the other face for a back face' do
      front = create(:magic_card, card_side: 'a', card_uuid: SecureRandom.uuid)
      back = create(:magic_card, card_side: 'b', card_uuid: SecureRandom.uuid, other_face_uuid: front.card_uuid)
      expect(back.front_face).to eq(front)
    end
  end

  describe '#price_change' do
    it 'delegates to the price trend service' do
      card = build(:magic_card)
      mock_service = instance_double(MagicCards::PriceTrend, price_change: 1.25)
      allow(MagicCards::PriceTrend).to receive(:new).and_return(mock_service)

      expect(card.price_change).to eq(1.25)
    end
  end

  describe '#price_trend' do
    it 'delegates to the price trend service with default arguments' do
      card = build(:magic_card)
      mock_service = instance_double(MagicCards::PriceTrend, trend: :rising)
      allow(MagicCards::PriceTrend).to receive(:new).and_return(mock_service)

      expect(card.price_trend).to eq(:rising)
      expect(mock_service).to have_received(:trend).with(days: 7, threshold_percent: 5.0)
    end

    it 'passes custom arguments to the price trend service' do
      card = build(:magic_card)
      mock_service = instance_double(MagicCards::PriceTrend, trend: :stable)
      allow(MagicCards::PriceTrend).to receive(:new).and_return(mock_service)

      expect(card.price_trend(days: 30, threshold_percent: 10.0)).to eq(:stable)
      expect(mock_service).to have_received(:trend).with(days: 30, threshold_percent: 10.0)
    end
  end

  # MagicCardColor holds the card's colors (mana cost and color indicator); MagicCardColorIdent holds its
  # Commander color identity, which also counts mana symbols in the rules text
  describe 'color associations' do
    def add_colors(join_model, card, *names)
      names.each { |name| join_model.create!(magic_card: card, color: Color.find_or_create_by!(name: name)) }
    end

    it 'reads colors and color identity separately for a mono-red card with a {G} ability' do
      card = create(:magic_card, card_type: 'Creature')
      add_colors(MagicCardColor, card, 'R')
      add_colors(MagicCardColorIdent, card, 'R', 'G')

      reloaded = described_class.find(card.id)

      expect(reloaded.colors.map(&:name)).to eq(%w[R])
      expect(reloaded.color_identities.map(&:name)).to match_array(%w[R G])
    end

    it 'gives a land no colors but an identity from its mana abilities' do
      land = create(:magic_card, card_type: 'Land')
      add_colors(MagicCardColorIdent, land, 'G')

      reloaded = described_class.find(land.id)

      expect(reloaded.colors).to be_empty
      expect(reloaded.color_identities.map(&:name)).to eq(%w[G])
    end
  end

  describe '#color_identity_string' do
    let(:card) do
      create(:magic_card).tap do |card|
        %w[U B].each { |name| MagicCardColorIdent.create!(magic_card: card, color: create(:color, name: name)) }
      end
    end

    def query_count(&)
      count = 0
      counter = ->(*, payload) { count += 1 unless payload[:name] == 'SCHEMA' }
      ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
      count
    end

    it 'joins the sorted color names' do
      expect(described_class.find(card.id).color_identity_string).to eq('BU')
    end

    it 'is empty for a colorless card' do
      expect(create(:magic_card).color_identity_string).to eq('')
    end

    it 'does not query when the identity is preloaded' do
      preloaded = described_class.includes(magic_card_color_idents: :color).find(card.id)
      string = nil

      expect(query_count { string = preloaded.color_identity_string }).to eq(0)
      expect(string).to eq('BU')
    end
  end

  describe 'finish predicates' do
    def card_with_finishes(*names)
      create(:magic_card).tap do |card|
        names.each { |name| MagicCardFinish.create!(magic_card: card, finish: Finish.create!(name: name)) }
      end
    end

    describe '#foil_available?' do
      it 'is true for a foil printing' do
        expect(card_with_finishes('nonfoil', 'foil').foil_available?).to be(true)
      end

      it 'is true for an etched-only printing' do
        expect(card_with_finishes('etched').foil_available?).to be(true)
      end

      it 'is false for a nonfoil-only printing' do
        expect(card_with_finishes('nonfoil').foil_available?).to be(false)
      end

      it 'is false when the card has no finishes' do
        expect(create(:magic_card).foil_available?).to be(false)
      end
    end

    describe '#non_foil_available?' do
      it 'is true for a nonfoil printing' do
        expect(card_with_finishes('nonfoil').non_foil_available?).to be(true)
      end

      it 'is false for a foil-only printing' do
        expect(card_with_finishes('foil').non_foil_available?).to be(false)
      end
    end

    describe '#etched_finish?' do
      it 'is true for an etched printing' do
        expect(card_with_finishes('etched').etched_finish?).to be(true)
      end

      it 'is false for a foil printing' do
        expect(card_with_finishes('foil').etched_finish?).to be(false)
      end
    end

    # the collection table renders these predicates a dozen times per row, so they have to read the
    # preloaded association rather than re-query - exists? ignored the preload entirely
    it 'issues no queries when :finishes is preloaded' do
      card_with_finishes('nonfoil', 'foil')
      cards = MagicCard.preload(:finishes).to_a

      queries = []
      subscriber = ActiveSupport::Notifications.subscribe('sql.active_record') do |*, payload|
        queries << payload[:sql] unless payload[:name].in?(%w[SCHEMA TRANSACTION])
      end

      cards.each { |card| [card.foil_available?, card.non_foil_available?, card.etched_finish?] }

      expect(queries).to be_empty
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end
  end
end
