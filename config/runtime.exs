import Config

if System.get_env("PHX_SERVER") do
  config :expensify, ExpensifyWeb.Endpoint, server: true
end

config :expensify, ExpensifyWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

if config_env() != :test do
  config :expensify, :twilio,
    account_sid: System.get_env("TWILIO_ACCOUNT_SID"),
    auth_token: System.get_env("TWILIO_AUTH_TOKEN"),
    from_number: System.get_env("TWILIO_FROM_NUMBER"),
    auth_secret: System.get_env("TWILIO_AUTH_SECRET")
end

config :expensify, :gemini, api_key: System.get_env("GEMINI_API_KEY")

config :expensify, :exchangerate, api_key: System.get_env("EXCHANGERATE_API_KEY")

if config_env() == :prod do
  database_path =
    System.get_env("DATABASE_PATH") ||
      raise """
      environment variable DATABASE_PATH is missing.
      For example: /data/expensify.db
      """

  config :expensify, Expensify.Repo,
    database: database_path,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "5"),
    journal_mode: :wal

  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :expensify, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :expensify, ExpensifyWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [ip: {0, 0, 0, 0, 0, 0, 0, 0}],
    secret_key_base: secret_key_base
end
