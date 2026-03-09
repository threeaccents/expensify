defmodule Expensify.Repo.Migrations.CreateExchangeRates do
  use Ecto.Migration

  def change do
    create table(:exchange_rates, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :from_currency, :text, null: false
      add :to_currency, :text, null: false
      add :rate, :decimal, precision: 10, scale: 6, null: false
      add :fetched_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:exchange_rates, [:from_currency, :to_currency, :fetched_at])
  end
end
