defmodule Expensify.Budget.HouseholdBudget do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "household_budgets" do
    field :monthly_income_usd, :decimal
    field :monthly_savings_goal_usd, :decimal
    field :safe_to_spend_usd, :decimal
    field :effective_month, :date

    timestamps(type: :utc_datetime, updated_at: false)
  end

  def changeset(budget, attrs) do
    budget
    |> cast(attrs, [
      :monthly_income_usd,
      :monthly_savings_goal_usd,
      :safe_to_spend_usd,
      :effective_month
    ])
    |> validate_required([
      :monthly_income_usd,
      :monthly_savings_goal_usd,
      :safe_to_spend_usd,
      :effective_month
    ])
    |> validate_number(:monthly_income_usd, greater_than: 0)
    |> validate_number(:monthly_savings_goal_usd, greater_than_or_equal_to: 0)
  end

  def base_query do
    from b in __MODULE__, as: :household_budget
  end

  def for_scope(query, _scope) do
    query
  end
end
