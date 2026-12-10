namespace :catalog do
  desc "Load or refresh measurement types, catalog metrics and devices from db/seeds (safe to rerun)"
  task seed: :environment do
    load Rails.root.join("db/seeds/catalog_support.rb")
    # Measurement types first: device files link to them by key.
    %w(catalog devices).each do |dir|
      Dir[Rails.root.join("db/seeds/#{dir}/*.rb")].sort.each do |file|
        puts "Seeding #{dir}/#{File.basename(file)}"
        ActiveRecord::Base.transaction { load file }
      end
    end
  end
end
