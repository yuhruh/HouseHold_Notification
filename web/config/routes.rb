Rails.application.routes.draw do
  # Auth (PRD §10)
  resource :session
  resources :passwords, param: :token
  resource :registration, only: %i[new create]
  resources :email_confirmations, only: %i[show new create update], param: :token
  post "auth/google" => "auth_handoffs#create", as: :google_sign_in
  get "auth/google_oauth2/callback" => "omniauth_callbacks#create"
  get "auth/failure" => "omniauth_callbacks#failure"

  # My Account and re-auth (PRD §13, §15)
  resource :account, only: %i[show update]
  resource :avatar, only: %i[update destroy]
  resources :tips, only: :update # a first-time tip was shown (Current.user.seen_tips)
  resources :dashboard_cards, only: :update # a ledger home starter card turned off or on (Current.user.dashboard_hidden)
  resources :settings_groups, only: :update # a Ledger settings menu group folded or opened (Current.user.settings_folded)
  get "avatars/:user_id" => "avatars#show", as: :user_avatar
  namespace :account do
    resource :email, only: %i[update destroy] do
      post :resend
    end
    resource :password, only: :update
    resources :notification_preferences, only: :update, param: :household_id
    resource :sessions, only: :destroy
    resource :google_identity, only: :destroy
    resource :deletion, only: %i[show create]
  end
  # Each My Account section on its own page (AccountsController::SECTIONS)
  get "account/:section" => "accounts#section", as: :account_section, constraints: { section: /profile|theme|email|password|sign_in|sessions|ledgers|notifications|devices/ }
  resource :reauthentication, only: %i[show create] do
    post :code
  end

  # Households (PRD §12, §12a)
  get "google_drive/callback" => "drive_backup_callbacks#show", as: :google_drive_callback
  resource :onboarding, only: :show
  resources :households, only: :create
  scope "h/:household_id", as: :household do
    get "/" => "households#show"
    resources :members, only: :index
    resources :member_devices, only: :destroy
    resource :settings, only: %i[show update], controller: "household_settings" do
      get :general
      get :backup
      get :activity
      get :danger
    end
    resource :gas_account, only: %i[show update destroy] do
      post :check
    end
    resource :electricity_account, only: %i[show update destroy]
    resource :water_account, only: %i[show update destroy]
    resource :forwarding_inbox, only: [] do
      post :setup_email
      post :forwarder, action: :add_forwarder
      delete :forwarder, action: :remove_forwarder
    end
    resource :drive_backup, only: %i[create update destroy] do
      post :run
    end
    resource :drive_restore, only: %i[show create destroy] do
      post :resume
    end
    resources :memberships, only: %i[update destroy] do
      post :leave, on: :collection
    end
    get "pending" => "pending#show", as: :pending
    get "coming_up" => "pending#coming_up", as: :coming_up
    # To Pay › ✓ Paid Automatically: ✕ Got It closes a bill's green card for you
    resources :autopaid, only: :update, controller: "autopaid"
    get "upcoming", to: redirect("/h/%{household_id}/pending") # the old address, in reminders already sent
    resource :dashboard, only: :show do
      get :drilldown, to: "dashboards/drilldowns#show"
    end
    # Vehicles: the household's cars and scooters, their fill-ups, km/L and fuel analysis. The tab was
    # called Car while it was a preview; its old address still opens it
    get "car", to: redirect("/h/%{household_id}/vehicles")
    # Export…: the fill-ups and the analysis of the vehicles and dates picked, as one CSV
    resource :vehicle_export, path: "vehicles/export", only: :show, controller: "vehicles/exports"
    resources :vehicles, only: %i[index new create edit update] do
      patch :archive, on: :member
    end
    # Old fill-ups from another app's backup (Scooter Helper): choose the file, check, import, undo
    resources :fill_up_imports, path: "vehicles/import", only: %i[new create show update] do
      member do
        post :commit
        post :undo
      end
    end
    # Spending: each person's own everyday spending (lunch, a haircut), a month calendar and its kinds
    # Import from another app (a CWMoney backup): file, kinds, paid with, check, then Import; Undo after
    resources :spending_imports, path: "spending/import", only: %i[new create show update] do
      member do
        post :commit
        post :undo
      end
    end
    # Export: all your spending, a year or some months (the sheet), or what Find found, as a CSV
    resource :spending_export, path: "spending/export", only: :show, controller: "spendings/exports"
    resources :spendings, path: "spending", only: %i[index new create edit update destroy]
    resources :fill_ups, only: %i[new create edit update destroy] do
      collection do
        get :scan
        post :scan, action: :scanned
        get :stations
      end
    end
    resources :reminder_deliveries, only: :index do
      post :resend, on: :member
      post :send_by_email, on: :member
      post :resend_all, on: :collection
    end
    resources :records do
      resources :photos, only: %i[create destroy]
      get "photos/:id(/:variant)" => "photos#show", as: :photo_file
      member do
        post :snooze, to: "snoozes#create"
        delete :snooze, to: "snoozes#destroy"
        post :restart_reminders
        get :done
      end
    end
    resource :bill_scan, only: %i[show update]
    resource :bill_pdf, only: :create
    resources :biller_codes, only: :create
    resources :imports, only: %i[new create show] do
      post :commit, on: :member
      post :undo, on: :member
    end
    resources :recurring_templates, path: "templates", except: :show do
      post :link, on: :member
    end
    # Ledger settings › Auto-pay: which kinds of bill pay themselves (the id is the category's)
    resources :autopays, path: "autopay", only: %i[index update]
    resources :categories, except: :show do
      post :archive, on: :member
      delete "aliases/:alias_id" => "categories#destroy_alias", on: :collection, as: :destroy_alias
    end
    resources :supply_categories, only: %i[new create edit update destroy] do
      post :archive, on: :member
      resource :my_color, only: %i[edit update], controller: "supply_category_colors"
    end
    resources :supply_units, only: :create
    resources :supplies do
      collection do
        get :restock, to: "supplies/purchases#pick"
        get :scan, to: "supplies/scans#show"
        get "scan/barcode", to: "supplies/scans#barcode", as: :scan_barcode
        get :exchange_rate, to: "supplies/exchange_rates#show"
        post :receipt, to: "supplies/receipts#new", as: :receipt_review
        post "receipt/save", to: "supplies/receipts#create", as: :receipt
        # Supplies › All's "out a while" card: archive the ticked ones; Undo
        post :tidy, to: "supplies/tidies#create"
        delete :tidy, to: "supplies/tidies#destroy"
      end
      post :archive, on: :member
      resource :put_back, only: :create, controller: "supplies/put_backs"
      resource :favorite, only: %i[create destroy], controller: "supplies/favorites"
      resources :purchases, only: %i[new create], controller: "supplies/purchases"
      resources :counts, only: %i[create edit update destroy], controller: "supplies/counts" do
        delete :undo_picks, on: :collection
      end
      resources :prices, only: %i[new create destroy], controller: "supplies/prices"
      resource :stock_details, only: %i[new create], controller: "supplies/stock_details"
      resources :barcodes, only: :destroy, controller: "supplies/barcodes"
      resource :combine, only: %i[new create], controller: "supplies/combines"
      resource :counted_in, only: %i[new create], controller: "supplies/counted_in"
      resource :keep_packs, only: :create, controller: "supplies/keep_packs"
      resource :open_box, only: %i[create destroy], controller: "supplies/open_boxes"
      resource :used_button, only: :create, controller: "supplies/used_buttons"
      resource :plan, only: :show, controller: "supplies/plans"
    end
    resources :payment_methods, except: :show do
      post :archive, on: :member
      get :from_notes, on: :collection
      post :from_notes, on: :collection, action: :assign_from_notes
      post :looks_right, on: :collection
    end
    resource :ownership_transfer, only: %i[new create]
    resource :deletion, only: %i[new create], controller: "household_deletions"
    resource :record_purge, only: %i[new create]
    resources :invitations, only: :create, controller: "household_invitations" do
      member do
        post :resend
        post :revoke
      end
    end
  end
  delete "push_subscriptions/current" => "push_subscriptions#destroy_current"
  resources :push_subscriptions, only: %i[create destroy]
  post "push_receipts/:token" => "push_receipts#create", as: :push_receipt
  resources :notifications, only: %i[index destroy] do
    collection do
      post :read_all
      delete :clear_read
      post :restore
    end
    member do
      patch :mark_read
      get :open
    end
  end
  resources :invitations, only: :index do
    member do
      post :accept
      post :decline
    end
  end
  get "invitations/:token" => "invitation_links#show", as: :invitation_link

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check

  # PWA
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "version" => "app_versions#show", as: :app_version
  post "version/everywhere" => "app_versions#everywhere", as: :app_version_everywhere
  # From the setup email: the ledger's forwarding address with a Copy button, no sign-in
  get "forward/:token" => "forwarding_addresses#show", as: :forwarding_address, constraints: { token: /[a-z0-9]{10}/ }
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # M0 spike (basic auth; removed after M5)
  namespace :spike do
    get "push" => "push#show"
    post "push/subscription" => "push#subscribe"
    post "push/sends" => "push#create_send"
    post "push/receipts/:token" => "push_receipts#create", as: :push_receipt
    get "checks" => "checks#show"
    post "checks/volume" => "checks#write_volume", as: :write_volume
    post "checks/error" => "checks#raise_error", as: :raise_error
    post "checks/email" => "checks#send_email", as: :send_email
    post "checks/backup" => "checks#run_backup", as: :run_backup
    get "charts" => "charts#show"
  end

  get "privacy" => "pages#privacy"
  # 📊 Stats: the whole app's counts, for the people in ADMIN_EMAILS only (404 for anyone else)
  namespace :admin do
    resource :stats, only: :show
  end
  # The public pages' beacon: seconds in view and time zone (VisitTracking, visit_controller.js)
  post "visits" => "page_visits#create", as: :page_visits
  get "guide" => "pages#guide"
  get "about" => "abouts#show", as: :about
  get "features" => "pages#features"
  post "demo" => "demo_sessions#create", as: :try_demo
  get "sitemap.xml" => "pages#sitemap", as: :sitemap, defaults: { format: :xml }
  patch "locale" => "locales#update"
  patch "theme" => "themes#update"
  resource :supply_palette, only: :update
  root "pages#home"
end
