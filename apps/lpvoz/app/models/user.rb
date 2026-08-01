class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :memberships, dependent: :destroy
  has_many :workspaces, through: :memberships
  has_many :created_operation_tasks,
    class_name: "OperationTask",
    foreign_key: :created_by_id,
    inverse_of: :created_by,
    dependent: :restrict_with_error
  has_many :assigned_operation_tasks,
    class_name: "OperationTask",
    foreign_key: :assignee_id,
    inverse_of: :assignee,
    dependent: :nullify
  has_many :created_agents,
    class_name: "Agent",
    foreign_key: :created_by_id,
    inverse_of: :created_by,
    dependent: :restrict_with_error
  has_many :published_agent_versions,
    class_name: "AgentVersion",
    foreign_key: :published_by_id,
    inverse_of: :published_by,
    dependent: :restrict_with_error
  has_many :created_cadences,
    class_name: "Cadence",
    foreign_key: :created_by_id,
    inverse_of: :created_by,
    dependent: :restrict_with_error
  has_many :created_contacts,
    class_name: "Contact",
    foreign_key: :created_by_id,
    inverse_of: :created_by,
    dependent: :restrict_with_error
  has_many :created_campaigns,
    class_name: "Campaign",
    foreign_key: :created_by_id,
    inverse_of: :created_by,
    dependent: :restrict_with_error
  has_many :published_cadence_versions,
    class_name: "CadenceVersion",
    foreign_key: :published_by_id,
    inverse_of: :published_by,
    dependent: :restrict_with_error

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :name, presence: true, length: { maximum: 120 }
  validates :email_address,
    presence: true,
    uniqueness: { case_sensitive: false },
    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: 12 }, allow_nil: true

  scope :active, -> { where(active: true) }

  def internal_access?
    active? && memberships.joins(:workspace).merge(Workspace.active).exists?
  end
end
