require 'rails_helper'

# Every response here is a turbo stream or JSON, so no layout renders
RSpec.describe 'Adding and removing user oracle tags', type: :request do
  let(:user) { create(:user) }
  let(:card) { create(:magic_card, name: 'Mind Stone', scryfall_oracle_id: SecureRandom.uuid, card_side: nil) }

  def sign_in(as)
    post login_path, params: { email: as.email, password: 'password123' }
  end

  def add(value)
    post card_oracle_tags_path, params: { magic_card_id: card.id, value: }, as: :turbo_stream
  end

  def remove(card_oracle_tag)
    delete card_oracle_tag_path(card_oracle_tag), params: { magic_card_id: card.id }, as: :turbo_stream
  end

  describe 'POST /card-oracle-tags' do
    it 'tags the card and re-renders its tags with the remove control' do
      sign_in(user)

      add('Pet Card')

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('text/vnd.turbo-stream.html')
      expect(response.body).to include(%(target="oracle_tags_#{card.id}"))
      expect(response.body).to include('pet card', 'Remove pet card', 'Tagged Mind Stone pet card.')
      expect(OracleTag.find_by(slug: 'pet-card')).to have_attributes(source: 'user', created_by: user)
    end

    it 'treats adding a tag the card already has as a no-op' do
      sign_in(user)
      add('pet-card')

      expect { add('pet-card') }.not_to change(CardOracleTag, :count)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Mind Stone is already tagged pet card.')
    end

    it 'turns a hidden tag away with an error toast' do
      create(:oracle_tag, slug: 'mana-rock', label: 'mana rock', disabled: true)
      sign_in(user)

      add('mana-rock')

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include('The mana rock tag has been hidden.')
    end

    it 'requires a login' do
      add('pet-card')

      expect(response).to have_http_status(:unauthorized)
      expect(CardOracleTag.count).to eq(0)
    end

    it 'throttles the 31st tag in a minute' do
      sign_in(user)
      30.times { |n| add("tag #{n}") }
      expect(response).to have_http_status(:ok)

      add('one too many')

      expect(response).to have_http_status(:too_many_requests)
    end
  end

  describe 'DELETE /card-oracle-tags/:id' do
    let(:author) { create(:user) }
    let(:tag) { create(:oracle_tag, :user_created, slug: 'pet-card', created_by: author) }
    let!(:tagging) do
      create(:card_oracle_tag, :by_user, oracle_tag: tag, user: author, scryfall_oracle_id: card.scryfall_oracle_id)
    end

    it 'lets the author remove their tag' do
      sign_in(author)

      remove(tagging)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(target="oracle_tags_#{card.id}"), 'Removed pet card from Mind Stone.')
      expect(CardOracleTag.exists?(tagging.id)).to be(false)
    end

    # someone else's tags are private, so the response does not even confirm the tagging exists
    it 'refuses anyone else, admins included' do
      [user, create(:user, role: '9001')].each do |other|
        sign_in(other)

        remove(tagging)

        expect(response).to have_http_status(:not_found)
      end
      expect(CardOracleTag.exists?(tagging.id)).to be(true)
    end

    it 'refuses a tagging that is not on the card named' do
      other = create(:card_oracle_tag, :by_user, oracle_tag: tag, user: author)
      sign_in(author)

      remove(other)

      expect(response).to have_http_status(:not_found)
      expect(CardOracleTag.exists?(other.id)).to be(true)
    end

    it 'shows a user only their own tags' do
      sign_in(user)
      add('another-tag')

      expect(response.body).to include('Remove another tag')
      expect(response.body).not_to include('pet card')
    end
  end

  describe 'GET /oracle_tags/search' do
    it 'offers a user tag only to someone who has put it on a card' do
      author = create(:user)
      mine = create(:oracle_tag, :user_created, slug: 'mana-pet', label: 'mana pet')
      create(:card_oracle_tag, :by_user, oracle_tag: mine, user: author)

      get search_oracle_tags_path, params: { q: 'mana' }, as: :json
      expect(response.parsed_body).to be_empty

      sign_in(author)
      get search_oracle_tags_path, params: { q: 'mana' }, as: :json
      expect(response.parsed_body).to eq([{ 'slug' => 'mana-pet', 'label' => 'mana pet' }])
    end

    it 'returns matching enabled tags as slug and label' do
      create(:oracle_tag, slug: 'mana-rock', label: 'mana rock')
      create(:oracle_tag, slug: 'mana-dork', label: 'mana dork', disabled: true)
      create(:oracle_tag, slug: 'removal', label: 'removal')

      get search_oracle_tags_path, params: { q: 'mana' }, as: :json

      expect(response.parsed_body).to eq([{ 'slug' => 'mana-rock', 'label' => 'mana rock' }])
    end

    it 'returns nothing for a blank query' do
      get search_oracle_tags_path, params: { q: ' ' }, as: :json

      expect(response.parsed_body).to eq([])
    end
  end
end
