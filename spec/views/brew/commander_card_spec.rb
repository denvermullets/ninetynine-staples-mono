require 'rails_helper'

# Renders the one partial, never the page: a full layout needs a built tailwind.css, which CI does
# not have.
RSpec.describe 'brew/_commander_card' do
  let(:card) { create(:magic_card) }
  let(:row) do
    { magic_card_id: card.id, edhrec_rank: 1200, completeness: 0.6, owned_pool: 40,
      bottleneck: 'ramp', matched: [] }
  end

  # The card sits inside the brew_commanders turbo frame. A link that leaves the frame to its default
  # makes Turbo look for that frame on the card page, find none, and show "Content missing".
  it 'sends Brew this to the whole page rather than the commanders frame' do
    html = ApplicationController.render(partial: 'brew/commander_card', locals: { row: row, card: card })
    link = Nokogiri::HTML(html).at_css("a[href='#{Rails.application.routes.url_helpers.magic_card_path(card)}']")

    expect(link['data-turbo-frame']).to eq('_top')
  end
end
