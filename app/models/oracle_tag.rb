# A functional ("oracle") tag, mostly from Scryfall's community Tagger project via the daily bulk file.
#
# Keyed on scryfall_id, not slug: Scryfall says slugs may be renamed and the uuid is the stable reference.
# User-created tags have no scryfall_id.
class OracleTag < ApplicationRecord
  SOURCES = %w[scryfall user].freeze

  has_many :card_oracle_tags, dependent: :delete_all
  has_many :descendant_links, class_name: 'OracleTagAncestor', foreign_key: :ancestor_id, dependent: :delete_all
  has_many :ancestor_links, class_name: 'OracleTagAncestor', foreign_key: :descendant_id, dependent: :delete_all
  belongs_to :created_by, class_name: 'User', optional: true

  validates :slug, presence: true, uniqueness: true
  validates :label, presence: true
  validates :source, inclusion: { in: SOURCES }

  # otag: joins the closure table, so a tag with no depth-0 row of its own is unsearchable. The ingest
  # rebuilds the closure wholesale (and upsert_all skips callbacks); this covers a tag created in between.
  after_create :add_self_ancestry

  scope :enabled, -> { where(disabled: false) }
  scope :alphabetical, -> { order(:label) }
  # When the ingest hands a user tag's slug to Scryfall the user tag keeps its label, so two tags can share
  # one. Scryfall's wins wherever a single tag is picked.
  # The tag rows themselves are shared names - a slug one user coined is reused when another types it - but
  # a user tag is only offered to people who have put it on a card.
  scope :visible_to, lambda { |user|
    where(source: 'scryfall').or(
      where(id: CardOracleTag.from_users.where(user_id: user&.id).select(:oracle_tag_id))
    )
  }
  scope :scryfall_first, -> { order(Arel.sql("CASE oracle_tags.source WHEN 'scryfall' THEN 0 ELSE 1 END")) }

  # Autocomplete: slug, label or alias containing the term, prefix matches and Scryfall's tags first.
  def self.search(term, limit: 20)
    term = term.to_s.strip.downcase
    return none if term.empty?

    like = "%#{sanitize_sql_like(term)}%"
    prefix = "#{sanitize_sql_like(term)}%"
    where('oracle_tags.slug LIKE :like OR LOWER(oracle_tags.label) LIKE :like OR ' \
          'EXISTS (SELECT 1 FROM unnest(oracle_tags.aliases) AS alias WHERE LOWER(alias) LIKE :like)', like:)
      .order(Arel.sql(sanitize_sql_array(['CASE WHEN oracle_tags.slug LIKE ? OR LOWER(oracle_tags.label) LIKE ? ' \
                                          'THEN 0 ELSE 1 END', prefix, prefix])))
      .scryfall_first.order(:label)
      .limit(limit)
  end

  TAGGER_URL = 'https://tagger.scryfall.com/tags/card/'.freeze

  # Attribution: every Scryfall tag links back to its page on Tagger. User tags have nowhere to link.
  def tagger_url
    return nil if scryfall_id.blank?

    "#{TAGGER_URL}#{ERB::Util.url_encode(slug)}"
  end

  # What someone typed after otag: - a slug, a label, or one of the community aliases. Case-insensitive
  # and hyphens are kept: tag slugs are hyphenated, unlike card_roles effects.
  def self.resolve(value)
    term = value.to_s.strip.downcase
    return nil if term.empty?

    find_by(slug: [term, term.tr(' ', '-')].uniq) ||
      scryfall_first.find_by('LOWER(label) = ?', term) ||
      scryfall_first.find_by('? = ANY(aliases)', term)
  end

  private

  def add_self_ancestry
    OracleTagAncestor.insert_all([{ ancestor_id: id, descendant_id: id, depth: 0 }],
                                 unique_by: %i[descendant_id ancestor_id])
  end
end
