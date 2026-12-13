module CommanderGames
  class SearchCommanders < Service
    def initialize(query:, limit: 20)
      @query = query.to_s.strip
      @limit = limit
    end

    def call
      return [] if @query.length < 2

      # Get the newest version of each commander (highest id per name). A printing found by its
      # flavor_name (Kefka Palazzo on a Purphoros) is its own entry, so that printing is the one picked
      newest_ids = MagicCard
                   .where(can_be_commander: true)
                   .where(*MagicCard.name_containing(@query))
                   .group(Arel.sql(printed_name_key))
                   .select('MAX(id) as id')

      MagicCard
        .where(id: newest_ids)
        .select(:id, :name, :image_small, :image_large)
        .order(:name)
        .limit(@limit)
    end

    private

    def printed_name_key
      MagicCard.sanitize_sql_array(
        ['CASE WHEN flavor_name ILIKE ? THEN flavor_name ELSE name END',
         "%#{MagicCard.sanitize_sql_like(@query)}%"]
      )
    end
  end
end
