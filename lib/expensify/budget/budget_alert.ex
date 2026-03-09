defmodule Expensify.Budget.BudgetAlert do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "budget_alerts" do
    field :alert_type, :string
    field :sent_at, :utc_datetime
    field :effective_month, :date

    timestamps(type: :utc_datetime, updated_at: false)
  end

  def changeset(alert, attrs) do
    alert
    |> cast(attrs, [:alert_type, :sent_at, :effective_month])
    |> validate_required([:alert_type, :sent_at, :effective_month])
  end

  def base_query do
    from a in __MODULE__, as: :budget_alert
  end

  def for_scope(query, _scope) do
    query
  end
end
