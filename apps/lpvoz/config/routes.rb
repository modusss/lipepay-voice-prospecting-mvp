Rails.application.routes.draw do
  namespace :api do
    namespace :internal do
      resources :voice_events, only: :create
      resources :call_contexts, only: :create
      resources :voice_operations, only: :create do
        post :cancel, on: :member
      end
    end
  end

  scope "/internal/v1", module: "api/internal", as: "internal_v1" do
    resources :voice_events, only: :create
    resources :call_contexts, only: :create
    resources :voice_operations, only: :create do
      post :cancel, on: :member
    end
  end

  get "login", to: "sessions#new", as: :new_session
  post "login", to: "sessions#create", as: :session
  delete "logout", to: "sessions#destroy", as: :logout
  resources :passwords, only: %i[new create edit update], param: :token, path: "senha"

  resource :dashboard, only: :show, controller: "dashboard"
  resources :agents, path: "agentes" do
    member do
      post :publish
      post :archive
      post :restore
    end
    resources :versions, only: :show, controller: "agent_versions", path: "versoes"
  end
  resources :flows, path: "fluxos", controller: "cadences" do
    member do
      post :publish
      post :archive
      post :restore
    end
    resources :steps, only: %i[create edit update destroy], controller: "cadence_steps", path: "etapas" do
      member do
        post :move_up
        post :move_down
      end
    end
    resources :versions, only: :show, controller: "cadence_versions", path: "versoes"
  end
  resources :contacts, path: "contatos" do
    member do
      post :suppress
      post :restore
    end
  end
  resources :voice_operations, path: "ligacoes", only: %i[index show new create] do
    member do
      post :cancel
      post :outcome
    end
  end
  resources :integrations, path: "integracoes", only: %i[index show new create] do
    member do
      post :rotate_secret
      post :revoke
    end
    resources :deliveries, only: [], controller: "integration_deliveries" do
      post :redeliver, on: :member
    end
  end
  resources :campaigns, path: "campanhas" do
    member do
      post :activate
      post :pause
      post :complete
      post :archive
    end
  end
  resources :tasks, path: "tarefas", controller: "operation_tasks" do
    member do
      post :start
      post :complete
      post :cancel
      post :reopen
    end
  end

  get "sobre", to: "home#index", as: :about
  root "dashboard#show"

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
end
