defmodule Expensify.Repo do
  use Ecto.Repo,
    otp_app: :expensify,
    adapter: Ecto.Adapters.Postgres
end
