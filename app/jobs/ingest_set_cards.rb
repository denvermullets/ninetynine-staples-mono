require 'open-uri'

# Ingests one set's cards and tokens from its mtgjson file.
#
# A set whose `data` hashes to the digest stored at its last full ingest is skipped, apart from the cards
# whose images are due a refresh. The digest leaves out the file's `meta` block, which carries the build
# date and so changes on every mtgjson build. force: true ingests the set whole - use it after changing
# what ingestion writes, since the source digest will not have moved.
class IngestSetCards < ApplicationJob
  queue_as :ingest

  def perform(set, force: false)
    all_info = fetch_set(set)

    puts "opening up #{set['name']}"
    boxset = Boxset.find_by(code: set['code'])
    digest = Digest::SHA256.hexdigest(all_info.to_json)

    update_boxset(boxset, set)
    return refresh_images(boxset, all_info) if !force && boxset.source_digest == digest

    process_cards(boxset, all_info['cards'])
    process_tokens(boxset, all_info['tokens'])
    link_tokens(all_info)
    boxset.update(source_digest: digest)
  end

  private

  def fetch_set(set)
    puts "loading #{set['name']} - #{set['code']}.json from mtgjson.com"
    source = URI.open("https://mtgjson.com/api/v5/#{set['code']}.json")
    puts "completed loading #{set['code']}.json from mtgjson.com"
    JSON.parse(source.read)['data']
  end

  def update_boxset(boxset, set)
    boxset.update(
      code: set['code'],
      name: set['name'],
      release_date: set['releaseDate'],
      base_set_size: set['baseSetSize'],
      total_set_size: set['totalSetSize'],
      set_type: set['type']
    )
  end

  def process_cards(boxset, cards)
    oracle_ids = []

    paper(cards).each do |card|
      puts "working on card #{card['name']}"
      magic_card = CardIngestion::CardCreator.call(boxset:, card_data: card)
      magic_card.boxset.update(valid_cards: true)
      oracle_ids << magic_card.scryfall_oracle_id if magic_card.scryfall_oracle_id.present?

      CardIngestion::AttributeCreator.call(magic_card:, card_data: card)
    end

    ProfileCardRolesJob.perform_later(oracle_ids: oracle_ids.uniq) if oracle_ids.present?
  end

  def process_tokens(boxset, tokens)
    paper(tokens).each do |token|
      puts "working on token #{token['name']}"
      magic_card = CardIngestion::CardCreator.call(boxset: boxset, card_data: token, is_token: true)

      CardIngestion::AttributeCreator.call(magic_card: magic_card, card_data: token)
    end
  end

  # the set is unchanged, so only CardCreator's image refresh has anything to do
  def refresh_images(boxset, all_info)
    due = CardIngestion::CardCreator.needing_images(boxset.magic_cards).pluck(:card_uuid).to_set
    puts "#{boxset.code} unchanged since last ingest, refreshing images for #{due.size} cards"
    return if due.empty?

    paper(all_info['cards']).each do |card|
      CardIngestion::CardCreator.call(boxset:, card_data: card) if due.include?(card['uuid'])
    end
    paper(all_info['tokens']).each do |token|
      CardIngestion::CardCreator.call(boxset:, card_data: token, is_token: true) if due.include?(token['uuid'])
    end
  end

  def paper(cards)
    Array(cards).select { |card| card['availability'].include?('paper') }
  end

  # after the tokens exist, so a link can find its token row
  def link_tokens(all_info)
    linked = CardIngestion::TokenLinker.from_set(all_info)
    puts "linked #{linked} card tokens"
  end
end
