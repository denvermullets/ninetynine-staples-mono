class ApplicationController < ActionController::Base
  include Pagy::Method
  include Authentication

  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  # allow_browser versions: :modern

  def after_login_path
    boxsets_path
  end

  def load_boxset_names
    Boxset.all_sets.map do |boxset|
      { id: boxset.id, name: boxset.name, code: boxset.code, keyrune_code: boxset.keyrune_code&.downcase || 'default' }
    end
  end
end
