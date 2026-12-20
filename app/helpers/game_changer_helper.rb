module GameChangerHelper
  # "Game Changer: Tutor", or just "Game Changer" for a card nobody has categorized yet
  def game_changer_title(game_changer)
    ['Game Changer', game_changer.category_label].compact.join(': ')
  end
end
