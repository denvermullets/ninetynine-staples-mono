require 'rails_helper'

RSpec.describe ViewportHelper, type: :helper do
  describe '#card_list_layouts' do
    it 'renders both lists when the viewport is unknown' do
      expect(helper.card_list_layouts(:lg)).to eq(%i[mobile desktop])
    end

    it 'renders both lists when the cookie is not a width' do
      helper.request.cookies[:viewport_width] = 'wide'
      expect(helper.card_list_layouts(:lg)).to eq(%i[mobile desktop])
    end

    it 'renders the desktop table at the breakpoint' do
      helper.request.cookies[:viewport_width] = '1024'
      expect(helper.card_list_layouts(:lg)).to eq([:desktop])
    end

    it 'renders the mobile cards just below it' do
      helper.request.cookies[:viewport_width] = '1023'
      expect(helper.card_list_layouts(:lg)).to eq([:mobile])
    end

    it 'measures against the breakpoint it is given' do
      helper.request.cookies[:viewport_width] = '800'
      expect(helper.card_list_layouts(:md)).to eq([:desktop])
    end
  end

  describe '#card_lists_data' do
    it 'tells the card-lists controller what was rendered and where the breakpoint is' do
      expect(helper.card_lists_data(:md, [:mobile])).to include(card_lists_breakpoint_value: 768,
                                                                card_lists_rendered_value: :mobile)
    end

    it 'reports both when both were rendered' do
      expect(helper.card_lists_data(:lg, %i[mobile desktop])).to include(card_lists_rendered_value: 'both')
    end
  end
end
