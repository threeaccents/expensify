defmodule Expensify.Repo.Migrations.CreateHouseholdBudgets do
  use Ecto.Migration

  def change do
    create table(:household_budgets, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :monthly_income_usd, :decimal, precision: 10, scale: 2, null: false
      add :monthly_savings_goal_usd, :decimal, precision: 10, scale: 2, null: false
      add :safe_to_spend_usd, :decimal, precision: 10, scale: 2, null: false
      add :effective_month, :date, null: false

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create index(:household_budgets, [:effective_month])
  end
end
