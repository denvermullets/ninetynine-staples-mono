require 'rails_helper'

# The builder, inbox and trade pages themselves are not requested here - they render a layout CI
# cannot build. What is left is everything that answers without rendering one: the guards on the way
# in, and the writes, which either redirect or come back as a turbo-stream toast.
RSpec.describe 'Trades', type: :request do
  let(:proposer) { create(:user, username: 'proposer', trades_public: true) }
  let(:recipient) { create(:user, username: 'recipient', trades_public: true) }
  let(:lotus) { create(:magic_card, name: 'Black Lotus', normal_price: 10, foil_price: 30) }

  def binder_row(user, trade_quantity: 4)
    collection = create(:collection, user: user, visibility: 'public')
    create(:collection_magic_card, collection: collection, magic_card: lotus, quantity: 4,
                                   trade_quantity: trade_quantity)
  end

  def item(row, side, quantity: 1)
    { collection_magic_card_id: row.id, side: side, quantity: quantity, foil_quantity: 0 }
  end

  # the builder posts its draft as JSON and asks for a turbo-stream back, the way the fetch does
  def turbo_stream_accept
    { 'Accept' => 'text/vnd.turbo-stream.html' }
  end

  def sign_in(user)
    post login_path, params: { email: user.email, password: 'password123' }
  end

  describe 'GET /trades/new' do
    it 'sends a logged-out visitor to the login page' do
      get new_trade_path(with: recipient.username)

      expect(response).to redirect_to(login_path)
    end

    it 'bounces a username it does not have' do
      sign_in(proposer)

      get new_trade_path(with: 'nobody')

      expect(response).to redirect_to(root_path)
    end

    it 'bounces a trade with yourself' do
      sign_in(proposer)

      get new_trade_path(with: proposer.username)

      expect(response).to redirect_to(root_path)
    end

    it 'bounces a counterparty whose trade list is private' do
      recipient.update!(trades_public: false)
      sign_in(proposer)

      get new_trade_path(with: recipient.username)

      expect(response).to redirect_to(root_path)
    end
  end

  describe 'POST /trades' do
    before { sign_in(proposer) }

    it 'creates the trade and sends the proposer to it' do
      mine = binder_row(proposer)
      theirs = binder_row(recipient)

      post trades_path, params: { with: recipient.username, message: 'fair?',
                                  items: { '0' => item(mine, 'proposer', quantity: 2),
                                           '1' => item(theirs, 'recipient') } }

      trade = Trade.last
      expect(response).to redirect_to(trade_path(trade))
      expect(trade).to have_attributes(proposer_id: proposer.id, recipient_id: recipient.id,
                                       message: 'fair?')
      expect(trade.items_for('proposer').sum(&:quantity)).to eq(2)
    end

    it 'refuses a counterparty whose trade list is private' do
      recipient.update!(trades_public: false)

      post trades_path, params: { with: recipient.username,
                                  items: { '0' => item(binder_row(proposer), 'proposer') } },
                        as: :turbo_stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('not accepting trade offers')
      expect(Trade.count).to be_zero
    end

    it 'refuses more copies than the owner has' do
      mine = binder_row(proposer, trade_quantity: 1)

      post trades_path, params: { with: recipient.username,
                                  items: { '0' => item(mine, 'proposer', quantity: 5) } },
                        as: :turbo_stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('available to trade')
      expect(Trade.count).to be_zero
    end

    it 'refuses a trade with yourself' do
      post trades_path, params: { with: proposer.username,
                                  items: { '0' => item(binder_row(proposer), 'proposer') } },
                        as: :turbo_stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('two different users')
      expect(Trade.count).to be_zero
    end
  end

  describe 'countering a trade' do
    let(:original) do
      Trades::Propose.call(proposer: proposer, recipient: recipient,
                           items: [item(binder_row(proposer), 'proposer')])[:trade]
    end

    it 'sends a counter the recipient cannot make back to the inbox' do
      sign_in(proposer)

      get new_trade_path(with: recipient.username, counter: original.id)

      expect(response).to redirect_to(trades_path)
    end

    it 'sends a counter on a trade that is no longer open back to the inbox' do
      original.update!(status: 'accepted')
      sign_in(recipient)

      get new_trade_path(with: proposer.username, counter: original.id)

      expect(response).to redirect_to(trades_path)
    end

    it 'writes the counter-offer, declines the original and sends the recipient to the new trade' do
      mine = binder_row(recipient)
      sign_in(recipient)

      post trades_path, params: { with: proposer.username, counter: original.id,
                                  items: { '0' => item(mine, 'proposer') } }

      counter = Trade.find_by(parent_trade_id: original.id)
      expect(response).to redirect_to(trade_path(counter))
      expect(counter).to have_attributes(proposer_id: recipient.id, recipient_id: proposer.id)
      expect(original.reload).to be_countered
    end

    it 'refuses to counter a trade the user is not on' do
      outsider = create(:user, username: 'outsider', trades_public: true)
      sign_in(outsider)

      post trades_path, params: { with: proposer.username, counter: original.id,
                                  items: { '0' => item(binder_row(outsider), 'proposer') } },
                        as: :turbo_stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('could not find that trade')
      expect(original.reload).to be_proposed
    end
  end

  describe 'POST /trades/preview' do
    before { sign_in(proposer) }

    it 'totals the draft without writing anything' do
      theirs = binder_row(recipient)

      post preview_trades_path, params: { with: recipient.username,
                                          items: [item(theirs, 'recipient', quantity: 2)] },
                                as: :json, headers: turbo_stream_accept

      expect(response.body).to include('trade_totals')
      expect(response.body).to include('$20.00')
      expect(Trade.count).to be_zero
    end

    it 'refuses a username it does not have' do
      post preview_trades_path, params: { with: 'nobody', items: [] }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  # answers with a bare turbo frame, so there is no layout in the way
  describe 'GET /trades/swaps' do
    let(:oracle_id) { SecureRandom.uuid }
    let(:asked_for) { create(:magic_card, name: 'Undead Warchief', scryfall_oracle_id: oracle_id) }
    let(:other_printing) { create(:magic_card, name: 'Undead Warchief', scryfall_oracle_id: oracle_id) }
    let(:mine) do
      create(:collection_magic_card, collection: create(:collection, user: recipient, visibility: 'public'),
                                     magic_card: asked_for, quantity: 1)
    end
    let(:original) do
      Trades::Propose.call(proposer: proposer, recipient: recipient,
                           items: [item(mine, 'recipient')])[:trade]
    end
    let!(:alternative) do
      create(:collection_magic_card, collection: create(:collection, user: recipient, visibility: 'public',
                                                                     name: 'Wretched Ranks'),
                                     magic_card: other_printing, quantity: 1)
    end

    it 'sends a logged-out visitor to the login page' do
      get swaps_trades_path(with: proposer.username, counter: original.id, row: mine.id)

      expect(response).to redirect_to(login_path)
    end

    it 'lists the other copies in the frame of the row being swapped' do
      sign_in(recipient)

      get swaps_trades_path(with: proposer.username, counter: original.id, row: mine.id)

      expect(response.body).to include("trade_swap_#{mine.id}", %(data-swap-row-id="#{alternative.id}"))
    end

    it 'offers only the finishes a copy has, one button each' do
      sign_in(recipient)

      get swaps_trades_path(with: proposer.username, counter: original.id, row: mine.id)

      expect(response.body).to include('data-swap-field="quantity"')
      expect(response.body).not_to include('data-swap-field="foil_quantity"')
    end

    it 'says which collection each copy lives in' do
      sign_in(recipient)

      get swaps_trades_path(with: proposer.username, counter: original.id, row: mine.id)

      expect(response.body).to include('In Wretched Ranks')
    end

    it 'prices a finish with no price of its own the way the totals do' do
      other_printing.update!(normal_price: 12, foil_price: 0)
      alternative.update!(foil_quantity: 1)
      sign_in(recipient)

      get swaps_trades_path(with: proposer.username, counter: original.id, row: mine.id)

      expect(response.body).to match(/1 foil at\s+\$12\.00/)
    end

    it 'says so when a card has no price at all' do
      other_printing.update!(normal_price: 0, foil_price: 0)
      sign_in(recipient)

      get swaps_trades_path(with: proposer.username, counter: original.id, row: mine.id)

      expect(response.body).to match(/1 regular at\s+no price/)
    end

    it 'sends a user who cannot counter the trade back to the inbox' do
      sign_in(proposer)

      get swaps_trades_path(with: recipient.username, counter: original.id, row: mine.id)

      expect(response).to redirect_to(trades_path)
    end

    it 'answers nothing without a trade being countered' do
      sign_in(recipient)

      get swaps_trades_path(with: proposer.username, row: mine.id)

      expect(response).to have_http_status(:not_found)
    end

    it 'answers nothing for a row that is not the user\'s own' do
      theirs = binder_row(proposer)
      sign_in(recipient)

      get swaps_trades_path(with: proposer.username, counter: original.id, row: theirs.id)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'GET /trades/rows' do
    let(:bolt) { create(:magic_card, name: 'Lightning Bolt') }

    def unlisted_bolt(user, visibility: 'public')
      create(:collection_magic_card, collection: create(:collection, user: user, visibility: visibility),
                                     magic_card: bolt, quantity: 2)
    end

    it 'sends a logged-out visitor to the login page' do
      get rows_trades_path(with: recipient.username, q: 'bolt')

      expect(response).to redirect_to(login_path)
    end

    it 'bounces a counterparty whose trade list is private' do
      recipient.update!(trades_public: false)
      sign_in(proposer)

      get rows_trades_path(with: recipient.username, q: 'bolt')

      expect(response).to redirect_to(root_path)
    end

    it 'searches the other user\'s unlisted cards, as rows of their side' do
      row = unlisted_bolt(recipient)
      sign_in(proposer)

      get rows_trades_path(with: recipient.username, q: 'bolt')

      expect(response.body).to include('trade_rows_recipient', %(data-row-id="#{row.id}"))
    end

    it 'searches the proposer\'s own cards when asked for their side' do
      mine = unlisted_bolt(proposer)
      theirs = unlisted_bolt(recipient)
      sign_in(proposer)

      get rows_trades_path(with: recipient.username, side: 'proposer', q: 'bolt')

      expect(response.body).to include('trade_rows_proposer', %(data-row-id="#{mine.id}"))
      expect(response.body).not_to include(%(data-row-id="#{theirs.id}"))
    end

    it 'prices each row per copy, so printings can be compared' do
      bolt.update!(normal_price: 5)
      unlisted_bolt(recipient)
      sign_in(proposer)

      get rows_trades_path(with: recipient.username, q: 'bolt')

      expect(response.body).to include('$5.00')
    end

    it 'never reaches into a private collection' do
      hidden = unlisted_bolt(recipient, visibility: 'private')
      sign_in(proposer)

      get rows_trades_path(with: recipient.username, q: 'bolt')

      expect(response.body).not_to include(%(data-row-id="#{hidden.id}"))
    end
  end

  describe 'GET /trades' do
    it 'sends a logged-out visitor to the login page' do
      get trades_path

      expect(response).to redirect_to(login_path)
    end
  end

  describe 'GET /trades/:id' do
    let(:trade) { create(:trade, proposer: proposer, recipient: recipient) }

    it 'sends a logged-out visitor to the login page' do
      get trade_path(trade)

      expect(response).to redirect_to(login_path)
    end

    it 'is a 404 for anyone who is not a party to the trade' do
      sign_in(create(:user, username: 'outsider'))

      get trade_path(trade)

      expect(response).to have_http_status(:not_found)
    end

    it 'is a 404 for a trade that does not exist' do
      sign_in(proposer)

      get trade_path(id: 0)

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'GET /trades/:id/cards/:item_id' do
    let(:trade) { create(:trade, proposer: proposer, recipient: recipient) }
    let!(:trade_item) { create(:trade_item, trade: trade, magic_card: lotus, side: 'recipient') }

    before { binder_row(proposer) }

    it 'is a 404 for anyone who is not a party to the trade' do
      sign_in(create(:user, username: 'outsider'))

      get card_trade_path(trade, trade_item)

      expect(response).to have_http_status(:not_found)
    end

    it 'is a 404 for an item from some other trade' do
      other = create(:trade_item, trade: create(:trade, proposer: proposer, recipient: create(:user)))
      sign_in(proposer)

      get card_trade_path(trade, other)

      expect(response).to have_http_status(:not_found)
    end

    it 'shows the viewer their own copies without the collection or want list controls while open' do
      sign_in(proposer)

      get card_trade_path(trade, trade_item, show_other_printings: true)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("card_details_#{lotus.id}")
      expect(response.body).not_to include('Add to want list')
      expect(response.body).not_to include('Delete Card')
    end

    it 'brings the want list control back once the trade is complete' do
      trade.update!(status: 'completed')
      sign_in(proposer)

      get card_trade_path(trade, trade_item)

      expect(response.body).to include('Add to want list')
    end
  end

  describe 'PATCH /trades/:id/transition' do
    let(:trade) { create(:trade, proposer: proposer, recipient: recipient) }

    it 'sends a logged-out visitor to the login page' do
      patch transition_trade_path(trade), params: { event: 'accept' }

      expect(response).to redirect_to(login_path)
      expect(trade.reload).to be_proposed
    end

    it 'is a 404 for anyone who is not a party to the trade' do
      sign_in(create(:user, username: 'outsider'))

      patch transition_trade_path(trade), params: { event: 'cancel' }

      expect(response).to have_http_status(:not_found)
      expect(trade.reload).to be_proposed
    end

    it 'lets the recipient answer and sends them back to the trade' do
      sign_in(recipient)

      patch transition_trade_path(trade), params: { event: 'accept' }

      expect(response).to redirect_to(trade_path(trade))
      expect(trade.reload).to be_accepted
    end

    it 'refuses a step the state machine does not allow the caller' do
      sign_in(proposer)

      patch transition_trade_path(trade), params: { event: 'accept' }, as: :turbo_stream

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('Only the recipient')
      expect(trade.reload).to be_proposed
    end
  end
end
