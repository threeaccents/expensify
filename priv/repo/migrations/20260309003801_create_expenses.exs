defmodule Expensify.Repo.Migrations.CreateExpenses do
  use Ecto.Migration

  def change do
    create table(:expenses, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :amount_usd, :decimal, precision: 10, scale: 4, null: false
      add :amount_original, :decimal, precision: 10, scale: 4, null: false
      add :original_currency, :text, null: false
      add :exchange_rate_used, :decimal, precision: 10, scale: 6
      add :merchant_id, references(:merchants, type: :binary_id, on_delete: :nilify_all)
      add :category_id, references(:categories, type: :binary_id, on_delete: :nilify_all)
      add :logged_by_user_id, references(:users, type: :binary_id, on_delete: :nilify_all)
      add :source, :text, null: false
      add :recurring_payment_id, :binary_id
      add :notes, :text
      add :occurred_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:expenses, [:logged_by_user_id])
    create index(:expenses, [:category_id])
    create index(:expenses, [:occurred_at])
  end
end
