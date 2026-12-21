require 'rails_helper'

RSpec.describe CollectionChangesHelper, type: :helper do
  let(:binder) { create(:collection, name: 'Binder') }

  def phrases(**attributes)
    helper.change_phrases(CollectionChange.new(collection: binder, action: 'changed', **attributes))
  end

  it 'spells out copies, status, board and printing' do
    details = { 'copies' => { 'regular' => [2, 0], 'proxy_foil' => [0, 1] }, 'status' => %w[staged owned],
                'board' => %w[mainboard commander], 'printing' => ['MH2 #1', 'M21 #2'] }

    expect(phrases(details:)).to eq(['−2 regular', '+1 proxy foil', 'finalized', 'set as commander', 'MH2 #1 → M21 #2'])
  end

  it 'says which way the copies went, and links a collection that still exists' do
    out = phrases(details: { 'copies' => { 'regular' => [1, 0] } }, related_collection: binder, related_name: 'Old')
    into = phrases(details: { 'copies' => { 'regular' => [0, 1] } }, related_name: 'Gone')

    expect(out.last).to match(%r{\Ato <a .*>Binder</a>\z})
    expect(into.last).to eq('from Gone')
  end

  it 'escapes names' do
    expect(phrases(details: {}, related_name: '<b>').last).to eq('from &lt;b&gt;')
  end

  it 'shows edits, without reprinting a description' do
    details = { 'visibility' => %w[public private], 'bracket_level' => [nil, 3], 'description' => %w[a b] }

    expect(phrases(action: 'edited', details:)).to eq(
      ['visibility public → private', 'bracket none → 3', 'description updated']
    )
  end
end
