namespace :devices do
  desc "Load or refresh device catalogs from db/seeds/devices/*.rb (safe to rerun)"
  task seed: :environment do
    Dir[Rails.root.join("db/seeds/devices/*.rb")].sort.each do |file|
      puts "Seeding #{File.basename(file)}"
      load file
    end
  end
end
