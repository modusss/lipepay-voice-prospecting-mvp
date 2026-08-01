class Campaign < ApplicationRecord
  belongs_to :workspace
  belongs_to :created_by, class_name: "User", inverse_of: :created_campaigns
  belongs_to :agent, optional: true
  belongs_to :cadence, optional: true
  has_many :campaign_contacts, dependent: :destroy
  has_many :contacts, through: :campaign_contacts

  enum :status,
    { draft: "draft", scheduled: "scheduled", active: "active", paused: "paused", completed: "completed", archived: "archived" },
    default: :draft,
    validate: true
  enum :channel_mode,
    { voice: "voice", whatsapp: "whatsapp", multichannel: "multichannel" },
    default: :voice,
    validate: true

  normalizes :slug, with: ->(slug) { slug.strip.downcase }
  before_validation :set_default_slug

  validates :name, presence: true, length: { maximum: 160 }
  validates :slug,
    presence: true,
    uniqueness: { scope: :workspace_id, case_sensitive: false },
    format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/ }
  validates :description, length: { maximum: 2_000 }
  validates :timezone, presence: true
  validate :associations_belong_to_workspace
  validate :active_configuration
  validate :date_order
  validate :valid_timezone

  scope :recent_first, -> { order(updated_at: :desc) }

  def activate!
    update!(status: :active)
  end

  def pause!
    raise ArgumentError, "Somente campanhas ativas podem ser pausadas." unless active?

    update!(status: :paused)
  end

  def complete!
    update!(status: :completed)
  end

  private
    def set_default_slug
      self.slug = name.to_s.parameterize if slug.blank?
    end

    def associations_belong_to_workspace
      errors.add(:created_by, "precisa pertencer ao workspace") if created_by.present? && workspace.present? && !workspace.users.exists?(id: created_by_id)
      errors.add(:agent, "precisa pertencer ao workspace") if agent.present? && agent.workspace_id != workspace_id
      errors.add(:cadence, "precisa pertencer ao workspace") if cadence.present? && cadence.workspace_id != workspace_id
    end

    def active_configuration
      return unless active?

      errors.add(:agent, "precisa estar publicado") unless agent&.published?
      errors.add(:cadence, "precisa estar publicado") unless cadence&.published?
      errors.add(:campaign_contacts, "precisa ter pelo menos um contato") if persisted? && campaign_contacts.empty?
    end

    def date_order
      return if starts_at.blank? || ends_at.blank? || ends_at > starts_at

      errors.add(:ends_at, "deve ser posterior ao início")
    end

    def valid_timezone
      TZInfo::Timezone.get(timezone) if timezone.present?
    rescue TZInfo::InvalidTimezoneIdentifier
      errors.add(:timezone, "não é válido")
    end
end
