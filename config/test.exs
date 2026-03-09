import Config

# Configure your database
config :expensify, Expensify.Repo,
  database: Path.expand("../expensify_test#{System.get_env("MIX_TEST_PARTITION")}.db", __DIR__),
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2,
  journal_mode: :wal

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :expensify, ExpensifyWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "NOAJS2FUQqnYACI1a/8CPu9sl3GWmGwJ+HpZBKxmj+HfyIAMpSDug2+cLTcLg5u8",
  server: false

# In test we don't send emails
config :expensify, Expensify.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Configure Oban for testing
config :expensify, Oban, testing: :inline

config :expensify, :twilio,
  account_sid: "test_account_sid",
  auth_token: "test_auth_token",
  from_number: "+15005550006",
  auth_secret: "test_auth_secret"

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
