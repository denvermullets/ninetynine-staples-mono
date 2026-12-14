require 'rails_helper'

RSpec.describe OracleTagging::AddToCard do
  let(:user) { create(:user) }
  let(:card) { create(:magic_card, name: 'Mind Stone', scryfall_oracle_id: SecureRandom.uuid) }

  def add(value, by: user, to: card) = described_class.call(user: by, magic_card: to, value:)

  it 'applies an existing Scryfall tag picked by slug' do
    rock = create(:oracle_tag, slug: 'mana-rock', label: 'mana rock')

    result = add('mana-rock')

    expect(result).to include(success: true, name: 'mana rock', added: true)
    expect(CardOracleTag.sole).to have_attributes(oracle_tag: rock, source: 'user', user:,
                                                  scryfall_oracle_id: card.scryfall_oracle_id)
  end

  it 'resolves a label or alias to the existing tag' do
    rock = create(:oracle_tag, slug: 'mana-rock', label: 'mana rock', aliases: ['rock'])

    add('Mana Rock')
    add('rock', to: create(:magic_card, scryfall_oracle_id: SecureRandom.uuid))

    expect(CardOracleTag.pluck(:oracle_tag_id)).to eq([rock.id, rock.id])
    expect(OracleTag.count).to eq(1)
  end

  it 'creates a user tag with a Scryfall-style slug for anything new' do
    result = add('  Pet Card!! ')

    tag = OracleTag.sole
    expect(tag).to have_attributes(slug: 'pet-card', label: 'pet card', source: 'user', created_by: user,
                                   scryfall_id: nil)
    expect(result).to include(success: true, name: 'pet card', added: true)
  end

  it 'makes a new tag searchable straight away' do
    add('pet-card')

    found = CardQuery::Builder.call(cards: MagicCard.all, terms: CardQuery::Parser.call(query: 'otag:pet-card').terms,
                                    viewer_id: user.id)
    expect(found).to contain_exactly(card)
  end

  it 'is a no-op when the card already has the tag from Scryfall' do
    rock = create(:oracle_tag, slug: 'mana-rock')
    create(:card_oracle_tag, oracle_tag: rock, scryfall_oracle_id: card.scryfall_oracle_id)

    expect(add('mana-rock')).to include(success: true, added: false)
    expect(CardOracleTag.from_users).to be_empty
  end

  it 'is a no-op when this user already added the tag to the card' do
    add('pet-card')

    expect(add('pet-card')).to include(success: true, added: false)
    expect(CardOracleTag.count).to eq(1)
  end

  # user tags are private, so someone else's tagging is invisible here and does not stand in for this one
  it 'gives each user their own tagging when two add the same tag to a card' do
    other = create(:user)
    add('pet-card', by: other)

    expect(add('pet-card')).to include(success: true, added: true)
    expect(CardOracleTag.pluck(:user_id)).to contain_exactly(other.id, user.id)
    expect(OracleTag.count).to eq(1)
  end

  it 'tags every printing at once, since tags hang off the oracle id' do
    reprint = create(:magic_card, name: 'Mind Stone', scryfall_oracle_id: card.scryfall_oracle_id)
    add('pet-card')

    expect(add('pet-card', to: reprint)).to include(added: false)
  end

  it 'prefers the Scryfall tag when a renamed user tag shares its label' do
    create(:oracle_tag, :user_created, slug: 'sweeper-user-1', label: 'sweeper')
    scryfall = create(:oracle_tag, slug: 'sweeper', label: 'sweeper')

    add('Sweeper')

    expect(CardOracleTag.sole.oracle_tag).to eq(scryfall)
  end

  it 'refuses a hidden tag' do
    create(:oracle_tag, slug: 'mana-rock', label: 'mana rock', disabled: true)

    expect(add('mana-rock')).to eq(error: 'The mana rock tag has been hidden.')
    expect(CardOracleTag.count).to eq(0)
  end

  it 'refuses blank, punctuation-only and overlong values' do
    expect(add('   ')).to include(:error)
    expect(add('!!!')).to include(:error)
    expect(add('a' * 61)).to include(:error)
    expect(OracleTag.count).to eq(0)
  end

  it 'refuses a card without an oracle id' do
    expect(add('pet-card', to: create(:magic_card, scryfall_oracle_id: nil))).to include(:error)
  end
end
