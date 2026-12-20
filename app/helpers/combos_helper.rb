module CombosHelper
  def combo_lines(text, separator: "\n")
    text.to_s.split(separator).map(&:strip).compact_blank
  end

  # Commander Spellbook's text is third-party and card_text_with_symbols marks its result html_safe,
  # so it is escaped first
  def combo_text(text)
    card_text_with_symbols(ERB::Util.html_escape(text).to_str)
  end
end
