FactoryBot.define do
  factory :commander_build_want do
    user
    scryfall_oracle_id { SecureRandom.uuid }
  end
end
