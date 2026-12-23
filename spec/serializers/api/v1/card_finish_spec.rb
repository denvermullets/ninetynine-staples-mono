require 'rails_helper'

RSpec.describe Api::V1::CardFinish do
  def card(*finishes, **attrs)
    create(:magic_card, finishes: finishes.map { |name| Finish.find_or_create_by!(name: name) }, **attrs)
  end

  it 'is nil for a plain copy of a printing that comes both ways' do
    expect(described_class.for(card('nonfoil', 'foil'), foil: false)).to be_nil
  end

  it 'is foil for a foil copy' do
    expect(described_class.for(card('nonfoil', 'foil'), foil: true)).to eq('foil')
  end

  it 'is foil for any copy of a foil-only printing' do
    expect(described_class.for(card('foil'), foil: false)).to eq('foil')
  end

  it 'is nil for a plain copy of a printing with no finishes recorded' do
    expect(described_class.for(card, foil: false)).to be_nil
  end

  it 'is etched only when the printing has no ordinary foil' do
    expect(described_class.for(card('nonfoil', 'etched'), foil: true)).to eq('etched')
    expect(described_class.for(card('nonfoil', 'foil', 'etched'), foil: true)).to eq('foil')
  end

  it 'is surge for a foil copy of a surge foil printing' do
    expect(described_class.for(card('foil', promo_types: %w[surgefoil universesbeyond]), foil: true)).to eq('surge')
  end
end
