require 'rails_helper'

RSpec.describe OracleTagging::RemoveFromCard do
  let(:author) { create(:user) }
  let(:tag) { create(:oracle_tag, :user_created, slug: 'pet-card', created_by: author) }
  let!(:tagging) { create(:card_oracle_tag, :by_user, oracle_tag: tag, user: author) }

  def remove(user, card_oracle_tag = tagging) = described_class.call(user:, card_oracle_tag:)

  it 'lets the author remove their tag, and drops a user tag left on no card' do
    expect(remove(author)).to eq(success: true, name: 'pet card')
    expect(CardOracleTag.exists?(tagging.id)).to be(false)
    expect(OracleTag.exists?(tag.id)).to be(false)
  end

  it 'keeps a user tag that is still on another card' do
    create(:card_oracle_tag, :by_user, oracle_tag: tag, user: author)

    remove(author)

    expect(OracleTag.exists?(tag.id)).to be(true)
  end

  it 'keeps a Scryfall tag when its last user tagging goes' do
    scryfall = create(:oracle_tag)
    user_tagging = create(:card_oracle_tag, :by_user, oracle_tag: scryfall, user: author)

    remove(author, user_tagging)

    expect(OracleTag.exists?(scryfall.id)).to be(true)
  end

  it 'refuses anyone else' do
    expect(remove(create(:user))).to eq(error: 'You can only remove tags you added.')
    expect(CardOracleTag.exists?(tagging.id)).to be(true)
  end

  it 'refuses an admin too, since user tags are private' do
    expect(remove(create(:user, role: '9001'))).to include(:error)
  end

  it 'keeps a user tag another user still has on the same card' do
    create(:card_oracle_tag, :by_user, oracle_tag: tag, scryfall_oracle_id: tagging.scryfall_oracle_id)

    remove(author)

    expect(OracleTag.exists?(tag.id)).to be(true)
  end

  it 'never removes a Scryfall tagging, even for an admin' do
    scryfall_tagging = create(:card_oracle_tag)

    expect(remove(create(:user, role: '9001'), scryfall_tagging)).to include(:error)
    expect(CardOracleTag.exists?(scryfall_tagging.id)).to be(true)
  end
end
