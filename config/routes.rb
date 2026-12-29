Rails.application.routes.draw do
  # Error pages
  match '/404', to: 'errors#not_found', via: :all
  match '/422', to: 'errors#unprocessable_entity', via: :all
  match '/500', to: 'errors#internal_server_error', via: :all

  # Authentication routes
  get 'sign_up', to: 'users/registrations#new', as: :sign_up
  post 'sign_up', to: 'users/registrations#create', as: :user_registration

  get 'login', to: 'users/sessions#new', as: :login
  post 'login', to: 'users/sessions#create'
  delete 'logout', to: 'users/sessions#destroy', as: :logout

  get 'confirm_email', to: 'users/email_confirmations#show', as: :confirm_email
  post 'confirm_email/resend', to: 'users/email_confirmations#create', as: :resend_confirm_email

  get 'password_resets/new', to: 'users/password_resets#new', as: :new_password_reset
  post 'password_resets', to: 'users/password_resets#create', as: :password_resets
  get 'password_resets/:token/edit', to: 'users/password_resets#edit', as: :edit_password_reset
  patch 'password_resets/:token', to: 'users/password_resets#update', as: :password_reset

  # Features page
  get 'features', to: 'features#show', as: :features

  # Settings routes
  get 'settings', to: 'settings#show', as: :settings
  post 'settings/move_collection', to: 'settings#move_collection', as: :move_collection
  post 'settings/reorder_collections', to: 'settings#reorder_collections', as: :reorder_collections
  post 'settings/update_column_visibility', to: 'settings#update_column_visibility', as: :update_column_visibility
  post 'settings/update_game_tracker_visibility', to: 'settings#update_game_tracker_visibility', as: :update_game_tracker_visibility
  post 'settings/update_trades_visibility', to: 'settings#update_trades_visibility', as: :update_trades_visibility
  post 'settings/update_wants_visibility', to: 'settings#update_wants_visibility', as: :update_wants_visibility
  post 'settings/update_theme', to: 'settings#update_theme', as: :update_theme
  delete 'settings/api_tokens', to: 'settings#revoke_all_api_tokens', as: :revoke_all_api_tokens
  delete 'settings/api_tokens/:id', to: 'settings#revoke_api_token', as: :revoke_api_token

  mount MissionControl::Jobs::Engine, at: '/jobs'

  namespace :admin do
    resources :tags, except: [:show]
    resources :game_changers, except: [:show], path: 'game-changers' do
      collection do
        get :search_cards
      end
    end
    resources :brackets, except: [:show]
    resources :deck_rules, except: [:show]
    resources :orphaned_cards, only: %i[index destroy], path: 'orphaned-cards'
    resources :oracle_tags, only: %i[index update], path: 'oracle-tags'
  end

  resources :card_oracle_tags, only: %i[create destroy], path: 'card-oracle-tags'
  get 'oracle_tags/search', to: 'oracle_tags#search', as: :search_oracle_tags

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get 'up' => 'rails/health#show', as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/*
  get 'service-worker' => 'rails/pwa#service_worker', as: :pwa_service_worker
  get 'manifest' => 'rails/pwa#manifest', as: :pwa_manifest

  root 'boxsets#index'

  post 'dashboard/ingest', to: 'dashboard#ingest', as: :dashboard_ingest
  post 'dashboard/ingest_prices', to: 'dashboard#ingest_prices', as: :dashboard_ingest_prices
  post 'dashboard/reset-collection', to: 'dashboard#reset_collections', as: :dashboard_reset_collections
  post 'dashboard/recalculate-deck-totals', to: 'dashboard#recalculate_deck_totals', as: :dashboard_recalculate_deck_totals
  post 'dashboard/clear-jobs', to: 'dashboard#clear_jobs', as: :dashboard_clear_jobs
  post 'dashboard/backfill-boxset-history', to: 'dashboard#backfill_boxset_history', as: :dashboard_backfill_boxset_history
  post 'dashboard/trim-boxset-history', to: 'dashboard#trim_boxset_history', as: :dashboard_trim_boxset_history
  post 'dashboard/backfill-price-change-weekly', to: 'dashboard#backfill_price_change_weekly', as: :dashboard_backfill_price_change_weekly
  post 'dashboard/backfill-scryfall-oracle-id', to: 'dashboard#backfill_scryfall_oracle_id', as: :dashboard_backfill_scryfall_oracle_id
  post 'dashboard/ingest-precon-decks', to: 'dashboard#ingest_precon_decks', as: :dashboard_ingest_precon_decks
  post 'dashboard/profile-card-roles', to: 'dashboard#profile_card_roles', as: :dashboard_profile_card_roles
  post 'dashboard/ingest-oracle-tags', to: 'dashboard#ingest_oracle_tags', as: :dashboard_ingest_oracle_tags

  resources :collection_imports, only: %i[new create], path: 'import-collection'
  resources :collection_exports, only: %i[index show], path: 'export-collection'

  get 'load_boxset', to: 'boxsets#load_boxset', as: :load_boxset
  get 'load_boxset_group', to: 'boxsets#group', as: :load_boxset_group
  get 'bulk-edit', to: 'bulk_edits#index', as: :bulk_edit
  get 'bulk-edit/table', to: 'bulk_edits#load_table', as: :bulk_edit_load_table
  post 'bulk-edit/save', to: 'bulk_edits#save', as: :bulk_edit_save
  get 'commanders', to: 'commanders#index', as: :commanders
  get 'load_commanders', to: 'commanders#load_commanders', as: :load_commanders
  post 'commanders/:magic_card_id/build', to: 'commander_build_wants#create', as: :commander_build_want
  delete 'commanders/:magic_card_id/build', to: 'commander_build_wants#destroy'
  get 'load_collection', to: 'collections#load', as: :load_collection
  resources :boxsets, only: [:index]
  resources :magic_cards, only: %i[show destroy]

  resources :precon_decks, only: %i[index show], path: 'precon-decks' do
    member do
      post :import_to_collection
    end
  end

  # route for loading collection quantity w/card_details
  get 'collection_magic_cards/quantity', to: 'collection_magic_cards#quantity', as: :collection_quantity
  post 'collection_magic_cards/update_collection', to: 'collection_magic_cards#update_collection', as: :collection_magic_cards_update
  post 'collection_magic_cards/transfer', to: 'collection_magic_cards#transfer', as: :transfer_collection_magic_cards
  post 'collection_magic_cards/adjust', to: 'collection_magic_cards#adjust', as: :adjust_collection_magic_cards
  post 'collection_magic_cards/update_trade', to: 'collection_magic_cards#update_trade', as: :update_trade_collection_magic_cards

  # want control inside the expanded card details; the user comes from the session
  post 'want_list_items', to: 'want_list_items#create', as: :want_list_items
  patch 'want_list_items/:id', to: 'want_list_items#update', as: :want_list_item
  delete 'want_list_items/:id', to: 'want_list_items#destroy'

  get 'boxset_card/:id', to: 'magic_cards#show_boxset_card', as: :boxset_magic_card
  get 'mobile_card_locations/:id', to: 'magic_cards#mobile_locations', as: :mobile_card_locations
  resources :collections, only: %w[new create update destroy] do
    member do
      get :edit_collection_modal
      get :confirm_destroy
    end
    resource :merge, only: %i[new create], controller: 'collection_merges'
    # everything that has happened to it, the owner's own
    resources :changes, only: :index, controller: 'collection_changes'
  end
  # a username can contain dots, which Rails would otherwise read as the start of a format
  constraints username: %r{[^/]+} do
    get 'collections/:username/overview', to: 'collections#overview', as: :collections_overview
    get 'collections/:username/stats', to: 'collection_stats#show', as: :collections_stats
    # one tab of analytics panels, fetched into the dashboard's turbo frame. Unconstrained on
    # purpose: CollectionStats::Dashboard::SECTIONS is the only list of valid sections, and a
    # reloadable app constant cannot be referenced here without autoloading during boot.
    get 'collections/:username/stats/:section', to: 'collection_stats#section',
                                                as: :collections_stats_section
    # the sets area's landing page - every set this collection touches, ranked by completion
    get 'collections/:username/sets', to: 'collection_sets#index', as: :collection_sets
    # one set, measured against this collection - what the completion panel's rows link into
    get 'collections/:username/sets/:code', to: 'collection_sets#show', as: :collection_set
    # the proxies this collection holds, and whether a real copy is sitting somewhere else
    get 'collections/:username/proxies', to: 'collection_proxies#show', as: :collection_proxies
    # every Reserved List printing, greyed where this user owns none of it - across all their
    # collections, because a card in another binder is still one they do not have to buy
    get 'collections/:username/reserved', to: 'collection_reserved#show', as: :collection_reserved
    # every card that moved, filterable - not under stats/, where the unconstrained :section would
    # swallow it
    get 'collections/:username/movers', to: 'collection_movers#show', as: :collection_movers
    # every card Card Kingdom is buying, as a pull list - the owner's own, so signed in only
    get 'collections/:username/sell', to: 'collection_sell#show', as: :collection_sell
    # commanders ranked by how much of the deck this collection could already fill
    get 'collections/:username/brew', to: 'brew#index', as: :collection_brew
    # "Brew this": a new commander deck for the signed-in user, whoever's collection was being browsed
    post 'brew/decks', to: 'brew#create_deck', as: :brew_deck
    # every copy marked for trade across this user's public collections - above the catch-all below,
    # or 'trades' is swallowed as a collection_id
    get 'collections/:username/trades', to: 'collection_trades#show', as: :collection_trades
    # the cards this user is looking for - above the catch-all below, or 'wants' is swallowed as a
    # collection_id
    get 'collections/:username/wants', to: 'collection_wants#show', as: :collection_wants
    get 'collections/:username(/:collection_id)', to: 'collections#show', as: :collection_show
    # Decks index and show routes
    get 'decks/:username', to: 'decks#index', as: :decks_index
    get 'decks/:username/:collection_id', to: 'collections#show_decks', as: :deck_show
  end

  # Deck comparison: nothing is saved, so the POST computes and answers with a turbo stream
  get 'deck-compare', to: 'deck_comparisons#show', as: :deck_compare
  post 'deck-compare', to: 'deck_comparisons#create'

  # which cards of a digital deck its owner already has
  get 'deck-builder/:id/ownership', to: 'deck_ownerships#show', as: :deck_ownership

  # Deck builder routes
  resources :deck_builder, path: 'deck-builder', only: [:show] do
    member do
      get :search
      get :suggestions
      post :add_card
      post :add_new_card
      delete :remove_card
      delete :delete_card
      post :swap_card
      patch :update_quantity
      post :finalize
      patch :set_commander
      patch :remove_commander
      get :confirm_remove_modal
      get :confirm_finalize_modal
      get :edit_deck_modal
      patch :update_deck
      get :transfer_card_modal
      post :transfer_card
      get :swap_printing_modal
      post :swap_printing
      patch :change_card_type
      get :choose_printing_modal
      get :swap_source_modal
      post :swap_source
      get :source_next_modal
      get :confirm_convert_modal
      post :convert_to_commander
      get :edit_quantity_modal
      get :find_replacements_modal
      get :tags_modal
      get :view_card
      get :export_modal
      get :bulk_import
      get :bulk_import_search
      post :import_decklist
      get :combos
      post :refresh_combos
      get :violations
    end
  end

  # Game tracker routes (username-scoped for public viewing)
  scope 'game-tracker' do
    # Modification routes (always authenticated, no username)
    resources :tracked_decks, path: 'decks', only: %i[new create edit update destroy], controller: 'game_tracker/tracked_decks' do
      collection do
        get :search_commanders
        get :matching_collections
      end
    end

    resources :commander_games, path: 'games', only: %i[new create edit update destroy], controller: 'game_tracker/commander_games' do
      collection do
        get :search_opponents
      end
    end
  end

  # Username-scoped routes for viewing (public if enabled)
  scope 'game-tracker/:username', as: 'game_tracker', constraints: { username: %r{[^/]+} } do
    get '/', to: 'game_tracker#show', as: ''
    resources :decks, only: %i[index show], controller: 'game_tracker/tracked_decks', as: 'tracked_decks'
    resources :games, only: %i[index show], controller: 'game_tracker/commander_games', as: 'commander_games'
  end

  # Following other users. Session-scoped, and the username rides in the body - see FollowsController
  get 'following', to: 'follows#index', as: :following
  post 'follows', to: 'follows#create', as: :follows
  delete 'follows', to: 'follows#destroy'
  # finding someone to follow by part of their username
  get 'players', to: 'players#index', as: :players

  # "Who has my wants" - always the signed-in user's own want list, so there is no username to scope by
  get 'wants/matches', to: 'want_matches#show', as: :want_matches
  # one want, and everyone with a copy of it marked for trade
  get 'wants/:id/traders', to: 'want_traders#show', as: :want_traders
  # a pasted decklist onto the signed-in user's own want list
  post 'wants/import', to: 'want_imports#create', as: :want_imports
  # the proxies they are holding onto their own want list
  post 'wants/import/proxies', to: 'want_imports#proxies', as: :want_proxy_imports

  # Trade builder, inbox and proposals. Every route here is session-scoped: who is proposing comes from
  # the session and who they are proposing to rides in the query string or the body, never the path.
  # Same split as the game tracker, where the username-scoped routes are the read-only half.
  scope 'trades' do
    resources :trades, path: '', only: %i[index show new create] do
      collection do
        post :preview
        # the builder's search of a user's cards that are not on their trade list
        get :rows
        # the other copies a counter-offer could give in place of one of its cards
        get :swaps
      end

      # accept / decline / cancel / complete, named in `event` - Trades::Transition decides the rest
      member do
        patch :transition
        # the details panel under one card on the trade page
        get 'cards/:item_id', action: :card, as: :card
      end
    end
  end

  # In-app notifications, always the signed-in user's own. Reading one goes on to whatever it is about.
  resources :notifications, only: :index do
    member do
      patch :read
    end

    collection do
      patch :read_all
    end
  end

  # The signed-in user's price alerts. new and edit answer with the modal, loaded into the layout's
  # price_alert_modal frame; the writes answer with turbo streams. A price band's worklist is the
  # cards that crossed it, ticked off one at a time or all at once.
  resources :price_alerts, only: %i[index new create edit update destroy] do
    resource :worklist, only: %i[show update], controller: 'price_band_worklists'
  end

  # JSON API for the Godot game client - see docs/api/v1.md
  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      get 'health', to: 'health#show'
      post 'sessions', to: 'sessions#create'
      delete 'sessions', to: 'sessions#destroy'
      get 'me', to: 'me#show'
      get 'following', to: 'following#index'
      resources :decks, only: %i[index show] do
        get :combos, to: 'deck_combos#show'
      end
      post 'combos', to: 'combos#create'
      post 'bracket', to: 'brackets#create'
      resources :precon_decks, only: %i[index show]
      post 'cards/batch', to: 'cards#batch'
      get 'cards/search', to: 'cards#search'
      get 'tokens', to: 'tokens#index'
      post 'rooms/join', to: 'rooms#join'
      resources :rooms, only: :create do
        member do
          post :start
          post :close
          post :game_record, action: :upload_game_record
          delete 'members/:user_id', action: :remove_member, as: :remove_member
        end
      end
      get 'game_records', to: 'game_records#index'
      get 'game_records/:room_id', to: 'game_records#show', as: :game_record
      # username can contain dots, so the segment takes anything up to the next slash
      get 'users/:username/decks', to: 'user_decks#index', as: :user_decks, constraints: { username: %r{[^/]+} }

      # keep last: anything unmatched under /api/v1 gets a JSON 404, not the HTML error page
      match '*unmatched', to: 'base#route_not_found', via: :all
    end
  end

  # Card scanner routes
  get 'scan-cards', to: 'card_scanner#show', as: :card_scanner
  get 'scan-cards/search', to: 'card_scanner#search', as: :card_scanner_search
  post 'scan-cards/add_to_collection', to: 'card_scanner#add_to_collection', as: :card_scanner_add
end
