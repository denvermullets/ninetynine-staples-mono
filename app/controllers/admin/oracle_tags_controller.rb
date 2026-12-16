# Hiding a Scryfall tag everywhere - Scryfall asks downstream apps to be able to drop an individual tag. A
# disabled tag stops rendering, stops matching otag: and is not offered for tagging. The ingest preserves
# the flag. User tags are private to their users and are not listed here.
module Admin
  class OracleTagsController < ApplicationController
    before_action :authenticate_user!
    before_action :ensure_admin

    def index
      @pagy, @oracle_tags = pagy(:offset, filtered_tags, limit: 50)
      @tagging_counts = CardOracleTag.from_scryfall.where(oracle_tag_id: @oracle_tags.map(&:id))
                                     .group(:oracle_tag_id).count
    end

    def update
      tag = OracleTag.where(source: 'scryfall').find(params[:id])
      tag.update!(disabled: ActiveModel::Type::Boolean.new.cast(params[:disabled]))

      redirect_back_or_to admin_oracle_tags_path,
                          notice: "#{tag.label} is #{tag.disabled? ? 'hidden' : 'shown again'}."
    end

    private

    def filtered_tags
      tags = OracleTag.where(source: 'scryfall')
      tags = params[:q].present? ? tags.search(params[:q], limit: nil) : tags.alphabetical
      params[:disabled] == '1' ? tags.where(disabled: true) : tags
    end

    def ensure_admin
      redirect_to(root_path, alert: 'Access denied') unless current_user&.role.to_i == 9001
    end
  end
end
