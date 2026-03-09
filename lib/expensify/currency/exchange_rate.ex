defmodule Expensify.Currency.ExchangeRate do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "exchange_rates" do
    field :from_currency, :string
    field :to_currency, :string
    field :rate, :decimal
    field :fetched_at, :utc_datetime

    timestamps(type: :utc_datetime)
  end

  def changeset(exchange_rate, attrs) do
    exchange_rate
    |> cast(attrs, [:from_currency, :to_currency, :rate, :fetched_at])
    |> validate_required([:from_currency, :to_currency, :rate, :fetched_at])
    |> validate_number(:rate, greater_than: 0)
  end

  def base_query do
    from e in __MODULE__, as: :exchange_rate
  end

  def for_scope(query, _scope) do
    query
  end
end
