class Product < ApplicationRecord
  belongs_to :category, optional: true

  # `optional: true` skips the existence check entirely; an unknown
  # category_id would hit the foreign key and 500 instead of a 422.
  # (`category_id?` is false for 0, so check presence of the raw value.)
  validates :category, presence: { message: "must exist" }, if: -> { category_id.present? }

  validates :name,  presence: true
  validates :price, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :stock, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :by_category, ->(id) { where(category_id: id) if id.present? }
  scope :search,      ->(q)  { where("name LIKE ? OR description LIKE ?", "%#{q}%", "%#{q}%") if q.present? }
end
