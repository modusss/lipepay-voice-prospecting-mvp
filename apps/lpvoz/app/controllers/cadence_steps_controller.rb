class CadenceStepsController < ApplicationController
  before_action :require_operation_management
  before_action :set_cadence
  before_action :set_step, only: %i[edit update destroy move_up move_down]

  def create
    @cadence_step = @cadence.cadence_steps.new(cadence_step_params)
    @cadence_step.position = @cadence.cadence_steps.maximum(:position).to_i + 1
    @cadence_step.configuration = step_configuration

    if @cadence_step.save
      redirect_to flow_path(@cadence), notice: "Etapa adicionada ao fluxo."
    else
      @steps = @cadence.cadence_steps.ordered
      @versions = @cadence.cadence_versions.includes(:published_by).order(version_number: :desc)
      render "cadences/show", status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    @cadence_step.assign_attributes(cadence_step_params)
    @cadence_step.configuration = step_configuration

    if @cadence_step.save
      redirect_to flow_path(@cadence), notice: "Etapa atualizada."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @cadence_step.destroy!
    normalize_positions
    redirect_to flow_path(@cadence), notice: "Etapa removida.", status: :see_other
  end

  def move_up
    @cadence_step.move_up!
    redirect_to flow_path(@cadence), notice: "Etapa movida.", status: :see_other
  end

  def move_down
    @cadence_step.move_down!
    redirect_to flow_path(@cadence), notice: "Etapa movida.", status: :see_other
  end

  private
    def set_cadence
      @cadence = current_workspace.cadences.find(params[:flow_id])
    end

    def set_step
      @cadence_step = @cadence.cadence_steps.find(params[:id])
    end

    def cadence_step_params
      params.require(:cadence_step).permit(:name, :description, :step_type)
    end

    def step_configuration
      params.require(:cadence_step).permit(
        :wait_amount,
        :wait_unit,
        :condition_field,
        :condition_operator,
        :condition_value,
        :message_template,
        :webhook_url,
        :task_instructions,
        :outcome
      ).to_h.compact_blank
    end

    def normalize_positions
      @cadence.cadence_steps.ordered.each_with_index do |step, index|
        step.update_column(:position, index + 1)
      end
    end

    def require_operation_management
      return if can_manage_operation?

      redirect_to flows_path, alert: "Seu perfil possui acesso somente para consulta."
    end
end
