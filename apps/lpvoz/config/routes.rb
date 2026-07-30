Rails.application.routes.draw do
  get "login", to: "sessions#new", as: :new_session
  post "login", to: "sessions#create", as: :session
  delete "logout", to: "sessions#destroy", as: :logout
  resources :passwords, only: %i[new create edit update], param: :token, path: "senha"

  resource :dashboard, only: :show, controller: "dashboard"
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
