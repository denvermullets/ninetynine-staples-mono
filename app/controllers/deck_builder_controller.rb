class DeckBuilderController < ApplicationController
  include DeckBuilderModals
  include DeckBuilderBulkImport
  include DeckBuilderCardActions
  include DeckBuilderRendering
  include DeckBuilderSearchPanel
  include DeckBuilderSourcing
  include DeckBuilderViewCard
  include DecksIndexStream
  include OwnCollectionParams

  before_action :prefer_full_page, only: :show
  before_action :set_deck
  before_action :set_deck_view_defaults
  before_action :authenticate_user!, except: %i[show view_card combos violations export_modal]
  # tags belong to the card, not the deck, so anyone signed in who can see the deck may tag its cards
  before_action :ensure_owner, except: %i[show view_card combos violations export_modal tags_modal]
  before_action -> { require_own_collections(:source_collection_id) }, only: %i[add_card swap_card swap_source]
  before_action :ensure_visible, only: %i[view_card combos violations export_modal tags_modal]

  helper_method :deck_view_state

  def show
    if @deck.hidden? && !@is_owner
      redirect_to root_path, alert: 'This deck is private'
      return
    end

    @search_scope = params[:search_scope] || 'all'
    load_deck_cards
    load_combo_data
    respond_to do |format|
      format.html
      format.turbo_stream { render_deck_cards_stream }
    end
  end

  def add_card
    result = DeckBuilder::AddCard.call(
      deck: @deck, magic_card_id: params[:magic_card_id], source_collection_id: params[:source_collection_id],
      card_type: params[:card_type] || 'regular', quantity: params[:quantity]
    )
    render_card_action_response(result, success_message: "Added #{result[:card_name]}")
  end

  def remove_card
    result = DeckBuilder::RemoveCard.call(deck: @deck, collection_magic_card_id: params[:card_id])
    render_card_action_response(result, success_message: result[:message])
  end

  def delete_card
    result = DeckBuilder::DeleteCard.call(deck: @deck, collection_magic_card_id: params[:card_id])
    render_card_action_response(result, success_message: result[:message], flash_type: 'error')
  end

  def swap_card
    result = DeckBuilder::SwapCard.call(
      deck: @deck, collection_magic_card_id: params[:card_id], source_collection_id: params[:source_collection_id]
    )
    render_card_action_response(result, success_message: "Swapped #{result[:card_name]}")
  end

  def add_new_card
    result = DeckBuilder::AddNewCard.call(
      deck: @deck, magic_card_id: params[:magic_card_id], card_type: params[:card_type], quantity: params[:quantity]
    )
    render_card_action_response(result, success_message: "Added #{result[:card_name]}")
  end

  def update_deck
    update_params = deck_params.to_h
    update_params[:tag_ids] = update_params[:tag_ids]&.reject(&:blank?) || []
    return render_error_toast(@deck.errors.full_messages.to_sentence) unless @deck.update(update_params)

    from_decks_index? ? render_decks_index_update : render_update_deck_success
  end

  def swap_source
    result = DeckBuilder::SwapSource.call(
      deck: @deck, collection_magic_card_id: params[:card_id],
      new_source_collection_id: params[:source_collection_id], new_magic_card_id: params[:magic_card_id],
      new_finish: params[:finish]
    )
    render_card_action_response(result, success_message: "Changed source to #{result[:source_name]}") do
      next_source_modal(after: params[:card_id]) if params[:one_by_one]
    end
  end

  def combos
    if @deck.hidden? && !@is_owner
      redirect_to root_path, alert: 'This deck is private'
      return
    end

    @deck_combos = DeckBuilder::LoadCombosPage.call(deck: @deck, oracle_id: params[:card])
    @combo_brackets = DeckRules::ComboBrackets.call(deck: @deck, deck_combos: @deck_combos)
    @filtered_card = find_filtered_card(params[:card])
    @included_count, @missing_count = @deck_combos.map(&:combo_type).tally.values_at('included', 'almost_included')
                                                  .map(&:to_i)
    @commander_names = @deck.commanders.map { |c| c.magic_card.name }.join(' & ')
  end

  def violations
    if @deck.hidden? && !@is_owner
      redirect_to root_path, alert: 'This deck is private'
      return
    end

    @violations_result = DeckRules::Evaluate.call(deck: @deck)
    render partial: 'violations', locals: { violations_result: @violations_result }
  end

  def refresh_combos
    SyncDeckCombosJob.perform_later(@deck.id)
    flash.now[:type] = 'success'
    render turbo_stream: turbo_stream.append('toasts', partial: 'shared/toast',
                                                       locals: { message: 'Checking for combos...' })
  end

  private

  # The stream only redraws parts of a deck page that is already open, and the page's own controls ask for
  # nothing else. A form's redirect accepts either, listing the stream first, and has to get the page.
  def prefer_full_page
    request.format = :html if request.accept.to_s.include?('text/html')
  end

  def find_filtered_card(oracle_id)
    return unless oracle_id.present?

    MagicCard.where(scryfall_oracle_id: oracle_id, card_side: [nil, 'a']).first
  end

  def set_deck
    @deck = Collection.includes(:tags).find(params[:id])
    @is_owner = current_user&.id == @deck.user_id
  end

  def ensure_owner
    redirect_to(root_path, alert: 'Access denied') unless @deck.user_id == current_user.id
  end

  def ensure_visible
    redirect_to(root_path, alert: 'This deck is private') if @deck.hidden? && !@is_owner
  end

  def load_deck_cards
    result = DeckBuilder::LoadCards.call(deck: @deck, grouping: @grouping, sort_by: @sort_by,
                                         viewer: current_user)
    @staged_cards, @needed_cards, @owned_cards = result.values_at(:staged_cards, :needed_cards, :owned_cards)
    @grouped_cards, @stats = result.values_at(:grouped_cards, :stats)
    # only commander decks show these, and a digital deck may not have its commander yet
    judged = @deck.commander_format? ? result : {}
    @bracket_result, @violations_result = judged.values_at(:bracket_result, :violations_result)
    @deck_tokens = DeckBuilder::LoadTokens.call(deck: @deck)
  end

  def load_combo_data
    combo_result = DeckBuilder::LoadCombos.call(deck: @deck)
    @combo_card_oracle_ids = combo_result[:combo_card_oracle_ids]
    @combos_checked_at = combo_result[:checked_at]
    @combo_count = combo_result[:combo_count]
    @deck_cards_changed = @combos_checked_at && @deck.combos_stale?
  end

  def invalidate_combos_for(oracle_id)
    return unless @deck.combos_checked_at && oracle_id.present?

    affected = @deck.deck_combos.joins(combo: :combo_cards)
                    .where(combo_cards: { oracle_id: oracle_id })
    return unless affected.exists?

    affected.destroy_all
    @deck.update_column(:combos_checked_at, nil) unless @deck.deck_combos.exists?
  end

  def set_deck_view_defaults
    @view_mode = @view_mode || params[:view_mode] || 'list'
    @grouping = @grouping || params[:grouping] || 'type'
    @sort_by = @sort_by || params[:sort_by] || 'mana_value'
  end

  # Card mutations happen through modals and standalone pages that would otherwise
  # come back without the user's sort/grouping choices. Every path they build gets
  # this merged in so the deck renders exactly as it did before the action.
  def deck_view_state
    { view_mode: @view_mode, grouping: @grouping, sort_by: @sort_by }
  end

  def deck_params = params.permit(:name, :description, :collection_type, :visibility, :bracket_level, tag_ids: [])
end
