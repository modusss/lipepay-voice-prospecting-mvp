class CadenceVersionsController < ApplicationController
  def show
    @cadence = current_workspace.cadences.find(params[:flow_id])
    @version = @cadence.cadence_versions.find(params[:id])
  end
end
