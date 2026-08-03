class AgentVersion < ApplicationRecord
  belongs_to :agent
  belongs_to :workspace
  belongs_to :published_by, class_name: "User", inverse_of: :published_agent_versions
  has_many :voice_operations, dependent: :restrict_with_error

  validates :version_number, numericality: { only_integer: true, greater_than: 0 }
  validates :version_number, uniqueness: { scope: :agent_id }
  validates :published_at, presence: true
  validate :workspace_matches_agent
  validate :publisher_belongs_to_workspace

  def readonly?
    persisted? || super
  end

  private
    def workspace_matches_agent
      return if agent.blank? || workspace.blank? || agent.workspace_id == workspace_id

      errors.add(:workspace, "precisa ser o mesmo do agente")
    end

    def publisher_belongs_to_workspace
      return if published_by.blank? || workspace.blank?
      return if workspace.users.exists?(id: published_by_id)

      errors.add(:published_by, "precisa pertencer ao workspace")
    end
end
