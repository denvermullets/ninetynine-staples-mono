# Finding other users by part of their username, to follow them or look at their collection.
#
# The form targets the results frame, so typing swaps the results and leaves the field alone. The
# frame replaces the page's URL as it goes: a follow button redirects back to that URL, and has to
# find the same results there for its own frame to be in the response.
class PlayersController < ApplicationController
  before_action :authenticate_user!

  def index
    @query = params[:q].to_s.strip
    @players = Players::Search.call(query: @query, viewer: current_user).to_a
    @following_ids = current_user.active_follows.where(followed: @players).pluck(:followed_id).to_set
  end
end
