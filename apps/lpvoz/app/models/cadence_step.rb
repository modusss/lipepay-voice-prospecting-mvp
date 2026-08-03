class CadenceStep < ApplicationRecord
  MVP_STEP_TYPES = %w[phone_call wait whatsapp_message manual_task end_flow].freeze

  DEFAULT_NAMES = {
    "phone_call" => "Realizar ligação",
    "whatsapp_message" => "Enviar WhatsApp",
    "wait" => "Aguardar",
    "condition" => "Avaliar condição",
    "webhook" => "Enviar webhook",
    "manual_task" => "Criar tarefa manual",
    "end_flow" => "Encerrar fluxo"
  }.freeze

  belongs_to :cadence, inverse_of: :cadence_steps
  belongs_to :workspace

  enum :step_type,
    {
      phone_call: "phone_call",
      whatsapp_message: "whatsapp_message",
      wait: "wait",
      condition: "condition",
      webhook: "webhook",
      manual_task: "manual_task",
      end_flow: "end_flow"
    },
    validate: true

  before_validation :set_workspace
  before_validation :set_default_name

  validates :name, presence: true, length: { maximum: 120 }
  validates :description, length: { maximum: 1_000 }
  validates :position,
    numericality: { only_integer: true, greater_than: 0 },
    uniqueness: { scope: :cadence_id }
  validate :workspace_matches_cadence

  scope :ordered, -> { order(:position) }

  def version_snapshot
    {
      "name" => name,
      "description" => description,
      "step_type" => step_type,
      "position" => position,
      "configuration" => configuration
    }
  end

  def move_up!
    sibling = cadence.cadence_steps.where("position < ?", position).reorder(position: :desc).first
    swap_positions_with!(sibling)
  end

  def move_down!
    sibling = cadence.cadence_steps.where("position > ?", position).reorder(:position).first
    swap_positions_with!(sibling)
  end

  private
    def set_workspace
      self.workspace = cadence&.workspace
    end

    def set_default_name
      self.name = DEFAULT_NAMES[step_type] if name.blank?
    end

    def workspace_matches_cadence
      return if cadence.blank? || workspace.blank? || cadence.workspace_id == workspace_id

      errors.add(:workspace, "precisa ser o mesmo do fluxo")
    end

    def swap_positions_with!(sibling)
      return unless sibling

      self.class.transaction do
        current_position = position
        sibling_position = sibling.position
        update_columns(position: 0, updated_at: Time.current)
        sibling.update!(position: current_position)
        update!(position: sibling_position)
      end
    end
end
