defmodule Expensify.Repo.Migrations.CreateBudgetAlerts do
  use Ecto.Migration

  def change do
    create table(:budget_alerts, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :alert_type, :text, null: false
      add :sent_at, :utc_datetime, null: false
      add :effective_month, :date, null: false

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create index(:budget_alerts, [:effective_month])
    create index(:budget_alerts, [:alert_type, :effective_month])
  end
end
