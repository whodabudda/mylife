# test/factories/dusers.rb
#require 'faker'


FactoryBot.define do
  factory :unit do
    # Define attributes for your Unit model
    name { Faker::Name.unique.name }
    displ_name {Faker::Lorem.word }
    duser_id { TestSupport.system_duser.id }
    after(:build) { |r| TestSupport.system_duser if r.duser_id == Duser.system_user }
    # Add other attributes as needed
  end
end
