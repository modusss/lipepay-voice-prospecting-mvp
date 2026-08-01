class CampaignContact < ApplicationRecord
  belongs_to :workspace
  belongs_to :campaign
  belongs_to :contact

  enum :status,
    { pending: "pending", eligible: "eligible", in_progress: "in_progress", completed: "completed", skipped: "skipped", failed: "failed" },
    default: :pending,
    validate: true

  validates :contact_id, uniqueness: { scope: :campaign_id }
  validates :attempts_count, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :records_belong_to_workspace

  private
    def records_belong_to_workspace
      return if workspace.blank?

      errors.add(:campaign, "precisa pertencer ao workspace") if campaign.present? && campaign.workspace_id != workspace_id
      errors.add(:contact, "precisa pertencer ao workspace") if contact.present? && contact.workspace_id != workspace_id
    end
end
