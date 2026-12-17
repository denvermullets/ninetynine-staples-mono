require 'rails_helper'

# Renders the one partial, never the page: a full layout needs a built tailwind.css, which CI does
# not have.
RSpec.describe 'brew/_commander_card' do
  let(:card) { create(:magic_card) }
  let(:row) do
    { magic_card_id: card.id, edhrec_rank: 1200, completeness: 0.6, owned_pool: 40,
      bottleneck: 'ramp', matched: [] }
  end

  def brew_form(can_brew:)
    html = ApplicationController.render(partial: 'brew/commander_card',
                                        locals: { row: row, card: card, can_brew: can_brew })
    Nokogiri::HTML(html).at_css("form[action='#{Rails.application.routes.url_helpers.brew_deck_path}']")
  end

  it 'posts Brew this with the card, to start a deck from it' do
    form = brew_form(can_brew: true)

    expect(form['method']).to eq('post')
    expect(form.at_css("input[name='magic_card_id']")['value']).to eq(card.id.to_s)
  end

  # A Turbo submission asks for a turbo stream through the redirect, and the deck builder answers
  # that with a stream of its own card list: the deck gets made and the page never leaves.
  it 'submits Brew this as a plain form so the redirect loads the deck builder' do
    expect(brew_form(can_brew: true)['data-turbo']).to eq('false')
  end

  it 'offers no Brew this to a visitor who is not signed in' do
    expect(brew_form(can_brew: false)).to be_nil
  end
end
