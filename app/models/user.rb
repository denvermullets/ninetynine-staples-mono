class User < ApplicationRecord
  include UserPreferences

  has_secure_password
  has_many :collections
  has_many :api_tokens, dependent: :destroy
  has_many :hosted_rooms, class_name: 'Room', foreign_key: :host_id, dependent: :destroy, inverse_of: :host
  has_many :room_memberships, dependent: :destroy
  has_many :tracked_decks, dependent: :destroy
  has_many :commander_games, dependent: :destroy
  has_many :collection_magic_cards, through: :collections
  has_many :proposed_trades, class_name: 'Trade', foreign_key: :proposer_id, dependent: :destroy,
                             inverse_of: :proposer
  has_many :received_trades, class_name: 'Trade', foreign_key: :recipient_id, dependent: :destroy,
                             inverse_of: :recipient
  has_many :notifications, dependent: :delete_all
  has_many :want_list_items, dependent: :delete_all
  has_many :card_oracle_tags, dependent: :delete_all
  has_many :commander_build_wants, dependent: :delete_all
  has_many :price_alerts, dependent: :destroy
  has_many :active_follows, class_name: 'Follow', foreign_key: :follower_id, dependent: :delete_all,
                            inverse_of: :follower
  has_many :passive_follows, class_name: 'Follow', foreign_key: :followed_id, dependent: :delete_all,
                             inverse_of: :followed
  has_many :following, through: :active_follows, source: :followed
  has_many :followers, through: :passive_follows, source: :follower

  validates :email, presence: true, uniqueness: { case_sensitive: false },
                    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :username, presence: true, uniqueness: { case_sensitive: false }
  validates :password, length: { minimum: 10 }, allow_nil: true

  normalizes :email, with: ->(email) { email.strip.downcase }

  generates_token_for :password_reset, expires_in: 1.hour do
    password_digest&.last(10)
  end

  generates_token_for :email_confirmation, expires_in: 24.hours do
    email
  end

  def confirmed?
    confirmed_at.present?
  end

  def confirm!
    update!(confirmed_at: Time.current)
  end

  # Game tracker visibility
  def game_tracker_public?
    game_tracker_public
  end

  def following?(user)
    user.present? && active_follows.exists?(followed_id: user.id)
  end

  def trades
    Trade.involving(self)
  end

  # every collection to its owner; to anyone else only the public ones - unlisted and private stay off
  # any list a visitor sees
  def collections_listed_to(viewer)
    viewer&.id == id ? collections : collections.publicly_listed
  end

  # copies marked for trade across every public collection - what other users are allowed to see
  def tradeable_cards
    collection_magic_cards.tradeable.merge(Collection.publicly_listed)
  end

  # Every real copy in a public collection, on the trade list or not - what a trade can be built from.
  # The trade list is where an offer starts, not the limit of it: anything the other user could
  # already see by browsing the collection can be asked for, and the builder marks what was not listed.
  def offerable_cards
    collection_magic_cards.offerable.merge(Collection.publicly_listed)
  end

  # the ones that can hold real cards, for anything that adds, moves or reports on owned copies
  def ordered_physical_collections
    ordered_collections.reject(&:digital_deck?)
  end

  def ordered_collections
    order = collection_order
    if order.present?
      collections.includes(:cover_card).sort_by { |c| [order.index(c.id) || Float::INFINITY, c.id] }
    else
      collections.includes(:cover_card).order(:id).to_a
    end
  end

  def move_collection(collection_id, direction)
    collection_id = collection_id.to_i
    current_order = ensure_collection_in_order(collection_id)
    return false unless current_order

    swap_collection_position(current_order, collection_id, direction)
  end

  # Saves a full ordering (e.g. from drag and drop). Ids that aren't the user's are dropped and any
  # collections left out keep their relative place at the end.
  def reorder_collections(collection_ids)
    own_ids = collections.order(:id).pluck(:id)
    ordered = Array(collection_ids).map(&:to_i).uniq & own_ids
    return false if ordered.empty?

    known = collection_order & own_ids
    self.collection_order = ordered + (known - ordered) + (own_ids - known - ordered)
    save
  end

  private

  def ensure_collection_in_order(collection_id)
    order = collection_order.presence || collections.order(:id).pluck(:id)
    return order if order.include?(collection_id)
    return nil unless collections.exists?(collection_id)

    order << collection_id
    order
  end

  def swap_collection_position(current_order, collection_id, direction)
    index = current_order.index(collection_id)
    new_index = { 'up' => index - 1, 'down' => index + 1, 'top' => 0 }[direction]
    return false if new_index.nil? || new_index == index
    return false if new_index.negative? || new_index >= current_order.length

    current_order.insert(new_index, current_order.delete_at(index))
    self.collection_order = current_order
    save
  end
end
