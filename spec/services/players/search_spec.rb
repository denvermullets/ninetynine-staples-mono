require 'rails_helper'

RSpec.describe Players::Search do
  let(:viewer) { create(:user, username: 'viewer') }

  def usernames(query, **)
    described_class.call(query: query, viewer: viewer, **).map(&:username)
  end

  it 'finds part of a username in any case, the ones starting with it first' do
    create(:user, username: 'big_storm')
    create(:user, username: 'Stormcrow')
    create(:user, username: 'someone')

    expect(usernames(' STORM ')).to eq(%w[Stormcrow big_storm])
  end

  it 'leaves out the viewer' do
    expect(usernames('viewer')).to be_empty
  end

  it 'needs two characters' do
    create(:user, username: 'storm')

    expect([usernames('s'), usernames(nil)]).to all(be_empty)
  end

  it 'takes wildcards literally' do
    create(:user, username: 'storm')

    expect([usernames('%%'), usernames('st_rm')]).to all(be_empty)
  end

  it 'never matches on email' do
    create(:user, username: 'storm', email: 'hidden@example.com')

    expect(usernames('hidden')).to be_empty
  end

  it 'stops at the limit' do
    3.times { |n| create(:user, username: "storm#{n}") }

    expect(usernames('storm', limit: 2)).to eq(%w[storm0 storm1])
  end
end
