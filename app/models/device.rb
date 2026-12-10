# A supported measuring device (system set-up data). See db/seeds/devices/.
class Device < ActiveRecord::Base
  has_many :device_metrics, -> { order(:position) }, dependent: :destroy

  validates :key, presence: true, uniqueness: true
  validates :name, :import_method, presence: true

  scope :active, -> { where(active: true) }
end
