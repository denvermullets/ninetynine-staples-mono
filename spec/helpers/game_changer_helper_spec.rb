require 'rails_helper'

RSpec.describe GameChangerHelper, type: :helper do
  it 'names the category' do
    expect(helper.game_changer_title(build(:game_changer, category: 'fast_mana')))
      .to eq('Game Changer: Permanent Fast Mana')
  end

  it 'leaves the category off an uncategorized card' do
    expect(helper.game_changer_title(build(:game_changer, category: nil))).to eq('Game Changer')
  end
end
