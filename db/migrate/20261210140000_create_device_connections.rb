# A user's authorized connection to a vendor cloud (e.g. Dexcom), where My Life
# is the OAuth client and pulls the user's data. Tokens are encrypted with
# Active Record encryption; text columns leave room for the ciphertext.
class CreateDeviceConnections < ActiveRecord::Migration[7.2]
  def change
    create_table :device_connections do |t|
      t.bigint   :duser_id,         null: false
      t.references :device,         null: false, foreign_key: true
      t.string   :environment,      null: false              # "sandbox" or "production"
      t.text     :access_token                               # encrypted
      t.text     :refresh_token                              # encrypted; single-use at Dexcom
      t.datetime :access_expires_at
      t.string   :status,           null: false, default: "connected"  # or "needs_reconnect"
      t.datetime :last_synced_at
      t.string   :last_error
      t.timestamps
    end
    add_index :device_connections, [:duser_id, :device_id], unique: true
  end
end
