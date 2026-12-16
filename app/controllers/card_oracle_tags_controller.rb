# Users adding their own private tags to a card, from the card details panel and the deck builder's tags
# modal. Both re-render only the tags partial, which has its own id so the surrounding panel's locals are
# not needed.
class CardOracleTagsController < ApplicationController
  before_action :require_login

  def create
    card = MagicCard.find(params[:magic_card_id])
    result = OracleTagging::AddToCard.call(user: current_user, magic_card: card, value: params[:value])
    return render_error_toast(result[:error]) if result[:error]

    render_tags(card, added_message(card, result))
  end

  def destroy
    card = MagicCard.find(params[:magic_card_id])
    # only the user's own rows: anyone else's are private, so not even their existence is confirmed
    card_oracle_tag = current_user.card_oracle_tags.find_by(id: params[:id],
                                                            scryfall_oracle_id: card.scryfall_oracle_id)
    return render_error_toast('That tag is no longer on this card.', status: :not_found) unless card_oracle_tag

    result = OracleTagging::RemoveFromCard.call(user: current_user, card_oracle_tag:)
    return render_error_toast(result[:error], status: :forbidden) if result[:error]

    render_tags(card, "Removed #{result[:name]} from #{card.name}.")
  end

  private

  def require_login
    render_error_toast('Log in to tag cards.', status: :unauthorized) unless logged_in?
  end

  def added_message(card, result)
    return "#{card.name} is already tagged #{result[:name]}." unless result[:added]

    "Tagged #{card.name} #{result[:name]}."
  end

  def render_tags(card, message)
    flash.now[:type] = 'success'
    render turbo_stream: [
      turbo_stream.replace("oracle_tags_#{card.id}", partial: 'magic_cards/oracle_tags', locals: { card: }),
      turbo_stream.append('toasts', partial: 'shared/toast', locals: { message: })
    ]
  end

  def render_error_toast(message, status: :unprocessable_content)
    flash.now[:type] = 'error'
    render turbo_stream: turbo_stream.append('toasts', partial: 'shared/toast', locals: { message: }), status:
  end
end
