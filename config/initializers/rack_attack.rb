Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new

# Throttle signup attempts by IP — 1 per hour
Rack::Attack.throttle('sign_up/ip', limit: 5, period: 1.hour) do |req|
  req.ip if req.path == '/sign_up' && req.post?
end

# Throttle login attempts by IP — 10 per 15 minutes
Rack::Attack.throttle('login/ip', limit: 10, period: 15.minutes) do |req|
  req.ip if req.path == '/login' && req.post?
end

# Throttle game client logins by IP — same as the web login, 10 per 15 minutes
Rack::Attack.throttle('api/sessions/ip', limit: 10, period: 15.minutes) do |req|
  req.ip if req.path == '/api/v1/sessions' && req.post?
end

# Throttle game client logins by email — 10 per 15 minutes, so spreading guesses across IPs doesn't
# get around the per-IP limit. The body is JSON, which Rack::Request#params doesn't parse
Rack::Attack.throttle('api/sessions/email', limit: 10, period: 15.minutes) do |req|
  if req.path == '/api/v1/sessions' && req.post?
    ActionDispatch::Request.new(req.env).request_parameters['email'].to_s.strip.downcase.presence
  end
end

# Throttle password reset by IP — 3 per hour
Rack::Attack.throttle('password_resets/ip', limit: 3, period: 1.hour) do |req|
  req.ip if req.path == '/password_resets' && req.post?
end

# Throttle password reset by email — 3 per hour
Rack::Attack.throttle('password_resets/email', limit: 3, period: 1.hour) do |req|
  req.params.dig('user', 'email').to_s.strip.downcase.presence if req.path == '/password_resets' && req.post?
end

# Throttle deck comparisons by IP — 30 per minute. Loose on purpose: every grouping, sort and view
# change re-submits the form
Rack::Attack.throttle('deck_compare/ip', limit: 30, period: 1.minute) do |req|
  req.ip if req.path == '/deck-compare' && req.post?
end

# Throttle card tagging by IP — 30 per minute. Every add can create a community-visible tag, so this caps
# how fast one client can fill autocomplete with junk
Rack::Attack.throttle('card_oracle_tags/ip', limit: 30, period: 1.minute) do |req|
  req.ip if req.path == '/card-oracle-tags' && req.post?
end

THROTTLED_HTML = <<~HTML.freeze
  <!DOCTYPE html>
  <html>
  <head>
    <title>Too Many Requests</title>
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <style>
      body {
        background-color: #141e22;
        color: #fefefe;
        font-family: system-ui, -apple-system, sans-serif;
        display: flex;
        align-items: center;
        justify-content: center;
        min-height: 100vh;
        margin: 0;
      }
      .container { text-align: center; max-width: 480px; padding: 2rem; }
      h1 { font-size: 3rem; margin-bottom: 0.5rem; }
      p { color: #859296; font-size: 1.125rem; line-height: 1.6; }
      a { color: #39db7d; text-decoration: none; }
      a:hover { text-decoration: underline; }
    </style>
  </head>
  <body>
    <div class="container">
      <h1>429</h1>
      <p>You're doing that too often. Please wait a bit and try again.</p>
      <p><a href="/">Back to home</a></p>
    </div>
  </body>
  </html>
HTML

# the game client gets the same JSON error envelope as the rest of /api/v1
THROTTLED_JSON = { error: { code: 'throttled', message: 'Too many requests. Try again later.' } }.to_json.freeze

Rack::Attack.throttled_responder = lambda do |request|
  if request.path.start_with?('/api/')
    [429, { 'Content-Type' => 'application/json', 'Retry-After' => '60' }, [THROTTLED_JSON]]
  else
    [429, { 'Content-Type' => 'text/html', 'Retry-After' => '60' }, [THROTTLED_HTML]]
  end
end
