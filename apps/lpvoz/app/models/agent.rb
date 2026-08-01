class Agent < ApplicationRecord
  SNAPSHOT_ATTRIBUTES = %w[
    name slug description channel_mode language provider llm_model voice_name
    instructions initial_message script knowledge_base tools collection_fields
    outcome_definitions settings
  ].freeze

  belongs_to :workspace
  belongs_to :created_by, class_name: "User", inverse_of: :created_agents
  has_many :agent_versions, dependent: :restrict_with_error
  has_many :cadences, dependent: :restrict_with_error

  enum :status,
    {
      draft: "draft",
      published: "published",
      archived: "archived"
    },
    default: :draft,
    validate: true

  enum :channel_mode,
    {
      outbound: "outbound",
      inbound: "inbound",
      multichannel: "multichannel"
    },
    default: :outbound,
    validate: true

  enum :provider,
    {
      openai: "openai",
      elevenlabs: "elevenlabs"
    },
    default: :openai,
    validate: true

  normalizes :slug, with: ->(slug) { slug.strip.downcase }

  before_validation :set_default_slug

  validates :name, presence: true, length: { maximum: 120 }
  validates :slug,
    presence: true,
    uniqueness: { scope: :workspace_id, case_sensitive: false },
    format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }
  validates :description, length: { maximum: 2_000 }
  validates :language, :llm_model, :voice_name, presence: true
  validate :creator_belongs_to_workspace

  scope :recent_first, -> { order(updated_at: :desc) }

  def publish!(user:)
    with_lock do
      version_number = agent_versions.maximum(:version_number).to_i + 1
      published_time = Time.current
      version = agent_versions.create!(
        workspace:,
        published_by: user,
        version_number:,
        snapshot: version_snapshot,
        published_at: published_time
      )

      update_columns(
        status: "published",
        published_version_number: version_number,
        published_at: published_time,
        updated_at: published_time
      )
      version
    end
  end

  def version_snapshot
    attributes.slice(*SNAPSHOT_ATTRIBUTES).deep_stringify_keys
  end

  private
    def set_default_slug
      self.slug = name.to_s.parameterize if slug.blank?
    end

    def creator_belongs_to_workspace
      return if created_by.blank? || workspace.blank?
      return if workspace.users.exists?(id: created_by_id)

      errors.add(:created_by, "precisa pertencer ao workspace")
    end
end
