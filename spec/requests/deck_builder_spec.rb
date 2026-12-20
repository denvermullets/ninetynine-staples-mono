require 'rails_helper'

RSpec.describe 'DeckBuilder', type: :request do
  let(:user) { create(:user) }
  let(:deck) { create(:collection, user: user, collection_type: 'deck') }

  let(:alpha) { create(:magic_card, name: 'Alpha Strike', mana_value: 6, boxset: create(:boxset)) }
  let(:zeta) { create(:magic_card, name: 'Zeta Bolt', mana_value: 1, boxset: create(:boxset)) }
  let(:doomed) { create(:magic_card, name: 'Doomed Card', mana_value: 3, boxset: create(:boxset)) }

  # Staged cards, since remove_card only applies to cards still in build mode
  let!(:cmc_alpha) do
    create(:collection_magic_card, collection: deck, magic_card: alpha, staged: true, staged_quantity: 1)
  end
  let!(:cmc_zeta) do
    create(:collection_magic_card, collection: deck, magic_card: zeta, staged: true, staged_quantity: 1)
  end
  let!(:cmc_doomed) do
    create(:collection_magic_card, collection: deck, magic_card: doomed, staged: true, staged_quantity: 1)
  end

  before { post login_path, params: { email: user.email, password: 'password123' } }

  # Sorting by name puts Alpha first; the default mana_value sort puts Zeta first,
  # so the resulting order tells us which sort the server actually applied.
  def rendered_order
    response.body.scan(/Alpha Strike|Zeta Bolt/).uniq
  end

  describe 'PATCH /deck-builder/:id/update_deck' do
    let(:tag) { Tag.create!(name: 'Spicy') }

    it 'redraws the decks index grid, with the new tag, when edited from there' do
      patch update_deck_deck_builder_path(deck, from: 'decks', sort: 'name_asc', group_by: 'tag'),
            params: { name: deck.name, tag_ids: ['', tag.id] }, as: :turbo_stream

      expect(deck.reload.tags).to eq([tag])
      expect(response.body).to include('target="deck_groups"', "collection_card_#{deck.id}", 'Spicy')
      expect(response.body).not_to include('target="deck-tags"')
    end

    it 'updates the deck builder header when edited from the builder' do
      patch update_deck_deck_builder_path(deck), params: { name: 'Renamed' }, as: :turbo_stream

      expect(response.body).to include('target="deck-name"')
      expect(response.body).not_to include('target="deck_groups"')
    end

    it 'carries the index view state into the edit form' do
      get edit_deck_modal_deck_builder_path(deck, from: 'decks', sort: 'name_asc', group_by: 'tag'),
          headers: { 'Turbo-Frame' => 'deck_modal' }

      expect(response.body).to include('from=decks', 'sort=name_asc', 'group_by=tag')
    end
  end

  describe 'DELETE /deck-builder/:id/remove_card' do
    it 'keeps the requested sort order when a card is removed' do
      delete remove_card_deck_builder_path(deck, card_id: cmc_doomed.id, sort_by: 'name', grouping: 'none'),
             headers: { 'Accept' => 'text/vnd.turbo-stream.html' }

      expect(response).to have_http_status(:ok)
      expect(rendered_order).to eq(['Alpha Strike', 'Zeta Bolt'])
    end

    it 'falls back to the default sort when none is given' do
      delete remove_card_deck_builder_path(deck, card_id: cmc_doomed.id, grouping: 'none'),
             headers: { 'Accept' => 'text/vnd.turbo-stream.html' }

      expect(response).to have_http_status(:ok)
      expect(rendered_order).to eq(['Zeta Bolt', 'Alpha Strike'])
    end
  end

  describe 'POST /deck-builder/:id/finalize' do
    let(:binder) { create(:collection, user: user, name: 'Binder') }
    let(:plains) { create(:magic_card, name: 'Plains') }

    before do
      CollectionMagicCard.where(collection: deck).delete_all
      create(:collection_magic_card, collection: binder, magic_card: plains, staged: false, needed: false,
                                     quantity: 1)
    end

    it 'refuses with the reason when a staged card is the wrong type for its source' do
      create(:collection_magic_card, collection: deck, magic_card: plains, source_collection_id: binder.id,
                                     staged: true, staged_foil_quantity: 1)

      expect { post finalize_deck_builder_path(deck), as: :turbo_stream }.not_to have_enqueued_job(FinalizeDeckJob)
      expect(response.body).to include('Can&#39;t finalize - fix 1 card first. Plains: Binder has 0 foil (1 regular)')
    end

    it 'queues the job when every staged card is covered' do
      create(:collection_magic_card, collection: deck, magic_card: plains, source_collection_id: binder.id,
                                     staged: true, staged_quantity: 1)

      expect { post finalize_deck_builder_path(deck), as: :turbo_stream }.to have_enqueued_job(FinalizeDeckJob)
    end
  end

  describe 'GET /deck-builder/:id/confirm_finalize_modal' do
    let(:binder) { create(:collection, user: user, name: 'Binder') }

    def finalize_message
      get confirm_finalize_modal_deck_builder_path(deck), headers: { 'Turbo-Frame' => 'deck_modal' }
      CGI.unescapeHTML(response.body)
    end

    it 'counts only staged copies with a source, leaving planned cards out' do
      cmc_alpha.update!(source_collection_id: binder.id, staged_quantity: 2)
      cmc_zeta.update!(source_collection_id: binder.id, staged_quantity: 0, staged_foil_quantity: 1)

      expect(finalize_message).to include(
        'This moves 3 staged cards out of their source collections and into this deck.',
        "Planned cards aren't affected — they stay planned until you own them."
      )
    end

    it 'uses the singular for one staged card' do
      cmc_alpha.update!(source_collection_id: binder.id)

      expect(finalize_message).to include('This moves 1 staged card out of its source collection')
    end

    it 'says nothing will move when every staged card is planned' do
      expect(finalize_message).to include('There are no staged cards to move.')
    end
  end

  describe 'GET /deck-builder/:id/edit_quantity_modal' do
    def field(name)
      Nokogiri::HTML(response.body).at_css("input[name=#{name}]")
    end

    it 'starts a planned card on the finish it holds, with no maximum' do
      cmc_alpha.update!(staged_quantity: 0, staged_proxy_quantity: 1)
      get edit_quantity_modal_deck_builder_path(deck, card_id: cmc_alpha.id, sort_by: 'name')

      expect(field('proxy_quantity')['value']).to eq('1')
      expect(field('proxy_quantity')['autofocus']).to be_present
      expect(field('proxy_quantity')['max']).to be_nil
      expect(response.body).to include('sort_by=name')
    end

    it 'opens for a needed card' do
      needed = create(:collection_magic_card, collection: deck, magic_card: doomed, needed: true, quantity: 3)
      get edit_quantity_modal_deck_builder_path(deck, card_id: needed.id)

      expect(field('quantity')['value']).to eq('3')
    end

    it 'opens for a finalized card, no longer limited by where it came from' do
      binder = create(:collection, user: user)
      create(:collection_magic_card, collection: binder, magic_card: doomed, quantity: 1)
      owned = create(:collection_magic_card, collection: deck, magic_card: doomed, quantity: 8,
                                             source_collection_id: binder.id)
      get edit_quantity_modal_deck_builder_path(deck, card_id: owned.id)

      expect(field('quantity')['value']).to eq('8')
      expect(field('quantity')['max']).to be_nil
      expect(response.body).to include('You own these copies')
    end

    it 'caps a card staged from a collection at what the source holds' do
      binder = create(:collection, user: user)
      create(:collection_magic_card, collection: binder, magic_card: alpha, quantity: 2)
      cmc_alpha.update!(source_collection_id: binder.id)
      get edit_quantity_modal_deck_builder_path(deck, card_id: cmc_alpha.id)

      expect(field('quantity')['max']).to eq('2')
    end

    it 'disables a finish the printing does not come in' do
      alpha.finishes << Finish.find_or_create_by!(name: 'nonfoil')
      get edit_quantity_modal_deck_builder_path(deck, card_id: cmc_alpha.id)

      expect(field('foil_quantity')['disabled']).to be_present
      expect(field('quantity')['disabled']).to be_nil
    end
  end

  describe 'PATCH /deck-builder/:id/update_quantity' do
    it 'saves what the modal sends and closes it' do
      patch update_quantity_deck_builder_path(deck, card_id: cmc_alpha.id),
            params: { quantity: 0, foil_quantity: 0, proxy_quantity: 2, proxy_foil_quantity: 0 }, as: :turbo_stream

      expect(cmc_alpha.reload.display_quantity_breakdown).to eq(proxy: 2)
      expect(response.body).to include('target="deck_modal"')
    end
  end

  describe 'GET /deck-builder/:id/tags_modal' do
    it 'shows the card\'s tags with the add field' do
      doomed.update!(scryfall_oracle_id: SecureRandom.uuid)
      tag = create(:oracle_tag, slug: 'spot-removal', label: 'spot removal')
      create(:card_oracle_tag, oracle_tag: tag, scryfall_oracle_id: doomed.scryfall_oracle_id)

      get tags_modal_deck_builder_path(deck, card_id: cmc_doomed.id), headers: { 'Turbo-Frame' => 'deck_modal' }

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Tags for Doomed Card', 'spot removal', "oracle_tags_#{doomed.id}",
                                       card_oracle_tags_path)
    end

    it 'lets someone other than the owner tag cards in a deck they can see' do
      post login_path, params: { email: create(:user).email, password: 'password123' }

      get tags_modal_deck_builder_path(deck, card_id: cmc_doomed.id)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Tags for Doomed Card')
    end
  end

  describe 'GET /deck-builder/:id/transfer_card_modal' do
    it 'carries the view state into the actions the modal submits to' do
      get transfer_card_modal_deck_builder_path(deck, card_id: cmc_doomed.id, sort_by: 'name', grouping: 'none')

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('sort_by=name')
      expect(response.body).to include('grouping=none')
    end
  end
  # Renders a bare partial, never the layout - a request spec that renders deck_builder/show needs a
  # built tailwind.css, which CI does not have. What the panel shows is covered by the service spec.
  describe 'GET /suggestions' do
    let(:commander_legality) { Legality.find_or_create_by!(name: 'commander') }

    let(:commander) do
      card = create(:magic_card, name: 'The Commander', scryfall_oracle_id: SecureRandom.uuid,
                                 card_side: nil, can_be_commander: true,
                                 card_type: 'Legendary Creature - Elf',
                                 text: 'Sacrifice another creature: draw a card.')
      create(:card_role, scryfall_oracle_id: card.scryfall_oracle_id, role: 'sacrifice',
                         effect: 'sacrifice_outlet', confidence: 0.9)
      card
    end

    # Stubbed so no request spec ever reaches Commander Spellbook.
    before { allow(SyncDeckCombosJob).to receive(:perform_later) }

    def set_commander!
      create(:collection_magic_card, collection: deck, magic_card: commander, board_type: 'commander')
    end

    it 'checks for combos in the background when the deck has never been checked' do
      set_commander!

      get suggestions_deck_builder_path(deck)

      expect(SyncDeckCombosJob).to have_received(:perform_later).with(deck.id, notify: false)
      expect(response.body).to include('Checking Commander Spellbook for combo pieces')
    end

    it 'does not re-check combos when the last check is still current' do
      set_commander!
      deck.update!(combos_checked_at: 1.minute.from_now)

      get suggestions_deck_builder_path(deck)

      expect(SyncDeckCombosJob).not_to have_received(:perform_later)
      expect(response.body).not_to include('Checking Commander Spellbook')
    end

    it 'renders the empty state when the deck has no commander' do
      get suggestions_deck_builder_path(deck)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Set a commander on this deck')
    end

    it 'renders the suggestions frame for a deck with a commander' do
      set_commander!
      suggestion = create(:magic_card, name: 'Spicy Sac Outlet', scryfall_oracle_id: SecureRandom.uuid,
                                       card_side: nil, edhrec_rank: 2500, boxset: create(:boxset))
      MagicCardLegality.find_or_create_by!(magic_card: suggestion, legality: commander_legality, status: 'Legal')
      create(:card_role, scryfall_oracle_id: suggestion.scryfall_oracle_id, role: 'sacrifice',
                         effect: 'sacrifice_outlet', confidence: 0.9)

      get suggestions_deck_builder_path(deck)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('<turbo-frame id="deck_suggestions"')
      expect(response.body).to include('Spicy Sac Outlet')
    end

    it 'narrows to one role when the role filter is used' do
      set_commander!

      get suggestions_deck_builder_path(deck, role: 'ramp')

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('role=ramp')
    end

    it 'refuses a deck the current user does not own' do
      other_deck = create(:collection, user: create(:user), collection_type: 'deck')

      get suggestions_deck_builder_path(other_deck)

      expect(response).not_to have_http_status(:ok)
    end
  end
end
