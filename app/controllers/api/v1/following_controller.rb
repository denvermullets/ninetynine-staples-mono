# The players the signed-in user follows, so the client can offer their decks without a username being
# typed. Their decks come from GET /api/v1/users/:username/decks
class Api::V1::FollowingController < Api::V1::BaseController
  # by username, as the web page lists them
  def index
    players, meta = paginate(current_api_user.following.order(Arel.sql('LOWER(users.username)')))
    render json: { data: Api::V1::FollowedPlayerSerializer.many(players), meta: meta }
  end
end
