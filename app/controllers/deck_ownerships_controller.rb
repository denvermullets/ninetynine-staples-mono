# Which cards of a digital deck its owner already has, for when it is time to build it on paper. Read
# only: the view options are the only params, and changing one reloads just the results frame.
class DeckOwnershipsController < ApplicationController
  VIEW_MODES = %w[list card].freeze

  before_action :authenticate_user!
  before_action :set_deck
  before_action :set_view_options

  def show
    @ownership = DeckOwnership::Check.call(deck: @deck, user: current_user)
    @grouped = @ownership[:tabs].transform_values do |rows|
      DeckComparison::GroupCards.call(cards: rows, grouping: @grouping, sort_by: @sort_by)
    end
  end

  private

  def set_deck
    @deck = current_user.collections.by_type(DigitalDeck::DIGITAL_TYPE).find_by(id: params[:id])
    redirect_to(root_path, alert: 'Pick one of your digital decks') unless @deck
  end

  def set_view_options
    @view_mode = whitelisted(params[:view_mode], VIEW_MODES, 'list')
    @tab = whitelisted(params[:tab], DeckOwnership::Check::TABS.map(&:to_s), 'available')
    @grouping = whitelisted(params[:grouping], DeckComparison::GroupCards::GROUPING_OPTIONS, 'type')
    @sort_by = whitelisted(params[:sort_by], DeckComparison::GroupCards::SORT_OPTIONS, 'mana_value')
  end

  def whitelisted(value, options, default)
    options.include?(value) ? value : default
  end
end
