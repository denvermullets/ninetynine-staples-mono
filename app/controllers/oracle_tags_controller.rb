# Autocomplete for the add-tag field: Scryfall's tags plus the ones this user has put on a card. Other
# people's tags are private to them. Hidden tags are never offered.
class OracleTagsController < ApplicationController
  def search
    tags = OracleTag.enabled.visible_to(current_user).search(params[:q]).pluck(:slug, :label)

    render json: tags.map { |slug, label| { slug:, label: } }
  end
end
