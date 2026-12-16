require 'open-uri'

# Fills card_tokens from each set's mtgjson file without re-ingesting the cards. IngestSetCards links
# tokens on every run, so this is only for catching up sets ingested before it did.
class BackfillCardTokens < ApplicationJob
  queue_as :ingest

  def perform(codes = nil)
    (codes || Boxset.order(:release_date).pluck(:code)).each { |code| link_set(code) }
  end

  private

  def link_set(code)
    data = JSON.parse(URI.open("https://mtgjson.com/api/v5/#{code}.json").read)['data']
    linked = CardIngestion::TokenLinker.from_set(data)
    Rails.logger.info("[BackfillCardTokens] #{code}: #{linked} links")
  rescue OpenURI::HTTPError, JSON::ParserError => e
    Rails.logger.info("[BackfillCardTokens] #{code}: skipped (#{e.message})")
  end
end
