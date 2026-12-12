Rails.application.routes.draw do
  # API docs UI/spec: not exposed in production (rswag gems are dev/test only).
  unless Rails.env.production?
    mount Rswag::Ui::Engine => "/api-docs"
    mount Rswag::Api::Engine => "/api-docs"
  end
  namespace :api do
    namespace :v1 do
      get "me" => "me#show"
      resources :payments, only: %i[index show create] do
        resources :logs, only: :index, controller: "payment_logs"
      end
    end
  end

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check # liveness (no dependencies)
  get "health" => "health#show" # readiness: database + Redis, see docs/api_conventions.md

  # Defines the root path route ("/")
  # root "posts#index"
end
