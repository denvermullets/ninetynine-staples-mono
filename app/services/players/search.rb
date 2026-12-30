module Players
  # Other users whose username contains the query, the ones starting with it first. Usernames only -
  # an email must never be a way to find somebody. The minimum length and the limit keep it a search
  # rather than a way to list every user.
  class Search < Service
    MIN_LENGTH = 2
    LIMIT = 20

    def initialize(query:, viewer:, limit: LIMIT)
      @query = query.to_s.strip
      @viewer = viewer
      @limit = limit
    end

    def call
      return User.none if @query.length < MIN_LENGTH

      term = User.sanitize_sql_like(@query)
      prefix_first = User.sanitize_sql_array(['users.username ILIKE ? DESC', "#{term}%"])

      User.where('users.username ILIKE ?', "%#{term}%")
          .where.not(id: @viewer.id)
          .order(Arel.sql(prefix_first), Arel.sql('LOWER(users.username)'))
          .limit(@limit)
    end
  end
end
