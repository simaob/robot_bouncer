Rails.application.routes.draw do
  root "pages#show"
  resources :messages, only: [ :new, :create ]
end
