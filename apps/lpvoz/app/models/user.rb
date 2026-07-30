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
