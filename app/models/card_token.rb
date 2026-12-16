# A card that makes a token, by name - see CardIngestion::TokenLinker
class CardToken < ApplicationRecord
  belongs_to :token, class_name: 'MagicCard'
end
