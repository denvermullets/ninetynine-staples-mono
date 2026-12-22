# For actions that hand a collection id from the request to a service: the services load whatever id they
# are given, so the controller has to refuse one that isn't the signed-in user's. A 404 rather than a 403,
# so the answer doesn't say whether the collection exists.
module OwnCollectionParams
  extend ActiveSupport::Concern

  private

  # a blank id is left for the action to deal with
  def require_own_collections(*keys)
    ids = keys.filter_map { |key| params[key].presence }
    current_user.collections.find(ids) if ids.any?
  end
end
