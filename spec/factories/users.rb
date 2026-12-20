FactoryBot.define do
  factory :user do
    # sequences rather than Faker, whose random values repeat often enough to trip the uniqueness validations
    sequence(:email) { |n| "user#{n}@example.com" }
    password { 'password123' }
    sequence(:username) { |n| "user#{n}" }
  end
end
