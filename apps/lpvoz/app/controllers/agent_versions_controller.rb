class AgentVersionsController < ApplicationController
  def show
    @agent = current_workspace.agents.find(params[:agent_id])
    @version = @agent.agent_versions.find(params[:id])
  end
end
