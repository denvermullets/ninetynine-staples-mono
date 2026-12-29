# A player the signed-in user follows: only what a stranger could see, since following gives no more
# access than that. No email.
class Api::V1::FollowedPlayerSerializer
  # one query for every player's deck count. The count matches what GET /users/:username/decks lists
  def self.many(players)
    players = players.to_a
    counts = Collection.decks.publicly_listed.where(user_id: players.map(&:id)).group(:user_id).count

    players.map do |player|
      { id: player.id, username: player.username, public_deck_count: counts.fetch(player.id, 0) }
    end
  end
end
