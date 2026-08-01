class Workspace < ApplicationRecord
  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :operation_tasks, dependent: :restrict_with_error
  has_many :agents, dependent: :restrict_with_error
  has_many :agent_versions, dependent: :restrict_with_error
  has_many :cadences, dependent: :restrict_with_error
  has_many :cadence_steps, dependent: :restrict_with_error
  has_many :cadence_versions, dependent: :restrict_with_error
  has_many :contacts, dependent: :restrict_with_error
  has_many :campaigns, dependent: :restrict_with_error
  has_many :campaign_contacts, dependent: :restrict_with_error

  normalizes :slug, with: ->(slug) { slug.strip.downcase }

  validates :name, presence: true, length: { maximum: 120 }
  validates :slug,
    presence: true,
    uniqueness: { case_sensitive: false },
    format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }

  scope :active, -> { where(active: true) }
end
