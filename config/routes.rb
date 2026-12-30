Rails.application.routes.draw do
  root "log#show"

  resources :workouts, only: %i[ show create update destroy ] do
    resources :sets, only: %i[ update destroy ], controller: "workout_sets"
    resources :exercises, only: :show, controller: "workout_exercises"
  end
  resources :programs do
    resources :weeks, only: %i[ create destroy ], param: :number do
      post :fill, on: :collection
    end
    resources :planned_workouts, only: %i[ new create ]
  end
  resources :planned_workouts, only: %i[ show update destroy ] do
    post :copy, on: :member
  end
  resource :weight, only: %i[ show update destroy ], controller: "weight"
  resources :exercises, only: %i[ create update ]

  resource :session
  resources :passwords, param: :token

  namespace :api do
    namespace :v1 do
      resource :me, only: %i[ show update ], controller: "me"
      resource :training_volume, only: :show
      resources :changes, only: :index

      constraints id: /\h{8}-\h{4}-\h{4}-\h{4}-\h{12}/ do
        resources :exercises, except: %i[ new edit ] do
          member do
            get :history
            get :records, action: :records_summary
          end
        end

        resources :programs, except: %i[ new edit ] do
          resources :planned_workouts, only: :create
        end
        resources :planned_workouts, only: %i[ show update destroy ]

        resources :workouts, except: %i[ new edit ] do
          post :start, on: :collection
        end
      end

      resources :body_weights, only: %i[ index update destroy ], param: :date
    end
  end

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker
end
