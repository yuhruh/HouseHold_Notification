# One person's own kinds of spending in a household (餐飲, 交通, 購物, 剪髮, 其他), made on their first
# visit to Spending (seed_for); more are added from the form's "New kind" chip. Private like the
# spending itself. A kind typed in by the person keeps its one name in name_zh, whatever the language;
# the starting ones also have an English name. color: a SupplyCategory colour (nil is grey)
class SpendingKind < ApplicationRecord
  DEFAULTS = [ [ "餐飲", "Food", "orange" ], [ "交通", "Transport", "teal" ], [ "購物", "Shopping", "pink" ],
               [ "剪髮", "Haircut", "purple" ], [ "其他", "Other", nil ] ].freeze
  # A new kind takes the next colour not used yet, in this order
  NEW_COLORS = %w[blue moss berry brown navy green].freeze

  belongs_to :household
  belongs_to :user
  has_many :spendings, dependent: :restrict_with_error

  normalizes :name_zh, :name_en, with: ->(name) { name.to_s.squish.presence }

  validates :name_zh, presence: true, length: { maximum: 20 }, uniqueness: { scope: %i[user_id household_id] }
  validates :name_en, length: { maximum: 20 }
  validates :color, inclusion: { in: SupplyCategory::COLORS }, allow_nil: true

  scope :active, -> { where(archived_at: nil) }
  # 其他 (Other) stays last, after kinds added later
  scope :ordered, -> { order(Arel.sql("spending_kinds.name_zh = '其他'"), :position, :id) }

  # The starting five, once per person and household
  def self.seed_for(user, household)
    return if where(user:, household:).exists?
    DEFAULTS.each_with_index do |(name_zh, name_en, color), position|
      create_with(name_en:, color:, position:).find_or_create_by!(user:, household:, name_zh:)
    end
  end

  # A kind the person typed: after the others, in a colour none of theirs has yet
  def self.add(user, household, name)
    mine = where(user:, household:)
    used = mine.pluck(:color)
    mine.new(name_zh: name, position: (mine.maximum(:position) || -1) + 1, color: NEW_COLORS.find { used.exclude?(it) })
  end

  def name = I18n.locale == :en ? name_en.presence || name_zh : name_zh
end
