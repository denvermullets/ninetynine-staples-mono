require 'rails_helper'

RSpec.describe BrewHelper, type: :helper do
  let(:bits) { Commanders::ColorMask::BITS }

  describe '#brew_color_toggle' do
    it 'adds a colour to the pick and takes it back out' do
      expect(helper.brew_color_toggle(nil, 'G')).to eq('G')
      expect(helper.brew_color_toggle(bits['G'], 'B')).to eq('BG')
      expect(helper.brew_color_toggle(bits['G'] + bits['B'], 'G')).to eq('B')
    end

    it 'clears the filter when the last colour comes off, rather than landing on colourless' do
      expect(helper.brew_color_toggle(bits['G'], 'G')).to be_nil
    end

    it 'keeps colourless as a pick of its own' do
      expect(helper.brew_color_toggle(bits['G'], 'C')).to eq('C')
      expect(helper.brew_color_toggle(0, 'C')).to be_nil
      expect(helper.brew_color_toggle(0, 'R')).to eq('R')
    end
  end

  describe '#brew_color_picked?' do
    it 'tells no filter apart from colourless' do
      expect(helper.brew_color_picked?(nil, 'C')).to be(false)
      expect(helper.brew_color_picked?(0, 'C')).to be(true)
      expect(helper.brew_color_picked?(bits['G'], 'G')).to be(true)
      expect(helper.brew_color_picked?(bits['G'], 'C')).to be(false)
    end
  end
end
