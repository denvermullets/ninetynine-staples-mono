require 'rails_helper'

# Every response here is a turbo stream, so no layout renders
RSpec.describe 'Marking commanders to build', type: :request do
  let(:user) { create(:user) }
  let(:card) {
    create(:magic_card, name: 'Atraxa, Grand Unifier', can_be_commander: true, scryfall_oracle_id: SecureRandom.uuid)
  }

  def sign_in(as)
    post login_path, params: { email: as.email, password: 'password123' }
  end

  def mark(target = card)
    post commander_build_want_path(target), as: :turbo_stream
  end

  def unmark(target = card)
    delete commander_build_want_path(target), as: :turbo_stream
  end

  describe 'POST /commanders/:magic_card_id/build' do
    it 'marks the commander by oracle id and swaps in the filled button' do
      sign_in(user)

      mark

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(target="build_want_#{card.id}"), 'Remove from commanders to build')
      expect(user.commander_build_wants.pluck(:scryfall_oracle_id)).to eq([card.scryfall_oracle_id])
    end

    it 'marks it once however many times it is pressed' do
      sign_in(user)

      2.times { mark }

      expect(response).to have_http_status(:ok)
      expect(user.commander_build_wants.count).to eq(1)
    end

    it 'covers every printing of the card' do
      reprint = create(:magic_card, name: card.name, can_be_commander: true,
                                    scryfall_oracle_id: card.scryfall_oracle_id)
      sign_in(user)

      mark(reprint)
      unmark(card)

      expect(user.commander_build_wants).to be_empty
    end

    it 'refuses a card without an oracle id' do
      sign_in(user)

      mark(create(:magic_card, can_be_commander: true, scryfall_oracle_id: nil))

      expect(response).to have_http_status(:unprocessable_content)
      expect(CommanderBuildWant.count).to eq(0)
    end

    it 'asks a logged-out visitor to log in' do
      mark

      expect(response).to have_http_status(:unauthorized)
      expect(response.body).to include('Log in to mark commanders to build.')
      expect(CommanderBuildWant.count).to eq(0)
    end
  end

  describe 'DELETE /commanders/:magic_card_id/build' do
    it "removes only the user's own mark and swaps in the empty button" do
      other = create(:commander_build_want, scryfall_oracle_id: card.scryfall_oracle_id)
      create(:commander_build_want, user:, scryfall_oracle_id: card.scryfall_oracle_id)
      sign_in(user)

      unmark

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Mark as a commander to build')
      expect(CommanderBuildWant.all).to contain_exactly(other)
    end
  end
end
