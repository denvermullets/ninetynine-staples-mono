# Marking a commander as one the user wants to build, from the commanders list. Both actions re-render
# only that row's button.
class CommanderBuildWantsController < ApplicationController
  before_action :require_login
  before_action :set_card

  def create
    # a double click races the unique index; either way the commander ends up marked
    CommanderBuildWant.insert({ user_id: current_user.id, scryfall_oracle_id: @card.scryfall_oracle_id },
                              unique_by: %i[user_id scryfall_oracle_id])
    render_button(true, "Added #{@card.name} to your commanders to build.")
  end

  def destroy
    current_user.commander_build_wants.where(scryfall_oracle_id: @card.scryfall_oracle_id).delete_all
    render_button(false, "Removed #{@card.name} from your commanders to build.")
  end

  private

  def require_login
    render_error_toast('Log in to mark commanders to build.', status: :unauthorized) unless logged_in?
  end

  def set_card
    @card = MagicCard.find(params[:magic_card_id])
    return if @card.scryfall_oracle_id.present?

    render_error_toast("#{@card.name} can't be marked to build.")
  end

  def render_button(wanted, message)
    flash.now[:type] = 'success'
    render turbo_stream: [
      turbo_stream.replace("build_want_#{@card.id}", partial: 'commanders/build_want_button',
                                                     locals: { card: @card, wanted: }),
      turbo_stream.append('toasts', partial: 'shared/toast', locals: { message: })
    ]
  end

  def render_error_toast(message, status: :unprocessable_content)
    flash.now[:type] = 'error'
    render turbo_stream: turbo_stream.append('toasts', partial: 'shared/toast', locals: { message: }), status:
  end
end
