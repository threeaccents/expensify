defmodule ExpensifyWeb.Forms.BudgetForm do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :monthly_income_usd, :decimal
    field :monthly_savings_goal_usd, :decimal
  end

  def changeset(form, attrs) do
    form
    |> cast(attrs, [:monthly_income_usd, :monthly_savings_goal_usd])
    |> validate_required([:monthly_income_usd, :monthly_savings_goal_usd])
    |> validate_number(:monthly_income_usd, greater_than: 0)
    |> validate_number(:monthly_savings_goal_usd, greater_than_or_equal_to: 0)
  end
end
