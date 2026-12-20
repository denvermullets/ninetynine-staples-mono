# For the data bracket detection is judged against: changing any of it can move every deck, so all saved
# brackets are cleared and each is worked out again the next time it's needed. A migration that skips
# these models has to call Collection.clear_detected_brackets itself.
module ResetsDetectedBrackets
  extend ActiveSupport::Concern

  included do
    after_save { Collection.clear_detected_brackets if saved_changes? }
    after_destroy { Collection.clear_detected_brackets }
  end
end
