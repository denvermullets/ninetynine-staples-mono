module DeckBuilderRendering
  extend ActiveSupport::Concern
  include DeckBuilderLocals

  private

  # the block can return a modal to open in place of the one the action came from
  def render_card_action_response(result, success_message:, flash_type: 'success')
    return render_error_toast(result[:error]) unless result[:success]

    flash.now[:type] = flash_type
    set_deck_view_defaults
    invalidate_combos_for(result[:removed_oracle_id]) if result[:removed_oracle_id]
    load_deck_cards
    load_combo_data
    next_modal = yield if block_given?
    streams = card_action_streams(success_message)
    streams << turbo_stream.replace('deck_modal', **next_modal) if next_modal
    render turbo_stream: streams
  end

  def render_deck_update_response(message, clear_modal: false)
    flash.now[:type] = 'success'
    set_deck_view_defaults
    load_deck_cards
    load_combo_data
    streams = deck_update_streams(message)
    streams << turbo_stream.update('deck_modal', '') if clear_modal
    render turbo_stream: streams
  end

  def render_deck_cards_stream
    render turbo_stream: deck_update_streams(nil).compact
  end

  def render_error_toast(message)
    flash.now[:type] = 'error'
    render turbo_stream: turbo_stream.append('toasts', partial: 'shared/toast', locals: { message: message })
  end

  def handle_finalize_success(result)
    msg = "Deck finalized! #{result[:cards_moved]} cards moved"
    msg += ", #{result[:cards_needed]} cards needed" if result[:cards_needed].positive?
    redirect_to decks_index_path(username: current_user.username), notice: msg, status: :see_other
  end

  def handle_finalize_failure(result)
    load_deck_cards
    render turbo_stream: [
      turbo_stream.update('deck_cards', partial: 'deck_builder/deck_cards'),
      turbo_stream.update('deck_stats', partial: 'deck_builder/deck_stats'),
      turbo_stream.update('deck_modal', ''),
      turbo_stream.append('toasts', partial: 'shared/toast', locals: { message: result[:error], type: 'error' })
    ], status: :unprocessable_entity
  end

  def render_update_deck_success
    flash.now[:type] = 'success'
    @deck.reload
    render turbo_stream: [
      turbo_stream.update('deck-name', @deck.name),
      turbo_stream.update('deck-description', @deck.description),
      turbo_stream.replace('deck-tags', partial: 'deck_tags_wrapper', locals: { deck: @deck }),
      turbo_stream.update('deck_modal', ''),
      change_log_stream,
      turbo_stream.append('toasts', partial: 'shared/toast', locals: { message: 'Deck updated successfully' })
    ]
  end

  def render_decks_index_update
    flash.now[:type] = 'success'
    render turbo_stream: [
      decks_index_stream(@deck.user),
      turbo_stream.update('deck_modal', ''),
      turbo_stream.append('toasts', partial: 'shared/toast', locals: { message: 'Deck updated successfully' })
    ]
  end

  def change_log_stream
    turbo_stream.replace('change_log', partial: 'collection_changes/lazy_frame', locals: { collection: @deck })
  end

  # no message means only the view changed (sorting, grouping), so there is nothing new in the log
  def deck_update_streams(message)
    [
      turbo_stream.update('deck_cards', partial: 'deck_cards', locals: deck_cards_locals),
      turbo_stream.update('deck_tokens', partial: 'deck_tokens', locals: { tokens: @deck_tokens }),
      turbo_stream.update('deck_stats', partial: 'deck_stats', locals: { stats: @stats }),
      turbo_stream.update('deck_bracket', partial: 'deck_bracket', locals: bracket_locals),
      turbo_stream.update('deck_violations', partial: 'violations', locals: violations_locals),
      (change_log_stream if message),
      turbo_stream.update('combo_actions', partial: 'combo_actions', locals: combo_actions_locals),
      (turbo_stream.append('toasts', partial: 'shared/toast', locals: { message: message }) if message)
    ]
  end

  def card_action_streams(success_message)
    deck_update_streams(success_message) + [
      turbo_stream.update('header_actions', partial: 'header_actions',
                                            locals: { deck: @deck, is_owner: @is_owner }),
      turbo_stream.update('deck_modal', '')
    ]
  end
end
