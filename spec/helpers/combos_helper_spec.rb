require 'rails_helper'

RSpec.describe CombosHelper, type: :helper do
  describe '#combo_lines' do
    it 'splits on newlines and drops blanks' do
      expect(helper.combo_lines("Cast it.\n\n Repeat. ")).to eq(['Cast it.', 'Repeat.'])
    end

    it 'splits on a custom separator' do
      results = 'Destroy all artifacts, creatures, Infinite mana'

      expect(helper.combo_lines(results, separator: /,\s+(?=[A-Z])/))
        .to eq(['Destroy all artifacts, creatures', 'Infinite mana'])
    end

    it 'is empty for nil' do
      expect(helper.combo_lines(nil)).to eq([])
    end
  end

  describe '#combo_text' do
    it 'renders mana symbols' do
      expect(helper.combo_text('Pay {2}{B/R}.')).to include('ms-2', 'ms-br').and(not_include_braces)
    end

    it 'escapes markup in the source text' do
      expect(helper.combo_text('<script>x</script>')).to eq('&lt;script&gt;x&lt;/script&gt;')
    end
  end

  def not_include_braces = satisfy('have no raw braces') { |html| html.exclude?('{') }
end
