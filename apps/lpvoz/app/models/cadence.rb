class Cadence < ApplicationRecord
  SNAPSHOT_ATTRIBUTES = %w[name slug description trigger_type].freeze

  belongs_to :workspace
  belongs_to :created_by, class_name: "User", inverse_of: :created_cadences
  belongs_to :agent, optional: true
  has_many :cadence_steps, -> { order(:position) }, dependent: :destroy, inverse_of: :cadence
  has_many :cadence_versions, dependent: :restrict_with_error

  enum :status,
    {
      draft: "draft",
      published: "published",
      archived: "archived"
    },
    default: :draft,
    validate: true

  enum :trigger_type,
    {
      manual: "manual",
      contact_added: "contact_added",
      api: "api"
    },
    default: :manual,
    validate: true

  normalizes :slug, with: ->(slug) { slug.strip.downcase }

  before_validation :set_default_slug

  validates :name, presence: true, length: { maximum: 120 }
  validates :slug,
    presence: true,
    uniqueness: { scope: :workspace_id, case_sensitive: false },
    format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }
  validates :description, length: { maximum: 2_000 }
  validate :creator_belongs_to_workspace
  validate :agent_belongs_to_workspace

  scope :recent_first, -> { order(updated_at: :desc) }

  def publish!(user:)
    errors.add(:cadence_steps, "precisa ter pelo menos uma etapa") if cadence_steps.empty?
    if cadence_steps.phone_call.exists? && !agent&.published?
      errors.add(:agent, "precisa estar publicado quando o fluxo possui ligação")
    end
    raise ActiveRecord::RecordInvalid, self if errors.any?

    with_lock do
      version_number = cadence_versions.maximum(:version_number).to_i + 1
      published_time = Time.current
      version = cadence_versions.create!(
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
    attributes.slice(*SNAPSHOT_ATTRIBUTES).deep_stringify_keys.merge(
      "agent_id" => agent_id,
      "agent_version_number" => agent&.published_version_number,
      "steps" => cadence_steps.map(&:version_snapshot)
    )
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

    def agent_belongs_to_workspace
      return if agent.blank? || workspace.blank? || agent.workspace_id == workspace_id

      errors.add(:agent, "precisa pertencer ao workspace")
    end
end
