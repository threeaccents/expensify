defmodule Expensify.Budget do
  import Ecto.Query

  alias Expensify.Budget.Actions.UpdateBudget
  alias Expensify.Budget.HouseholdBudget
  alias Expensify.Repo

  def update(params) do
    case UpdateBudget.perform(params) do
      {:ok, token} -> {:ok, token.budget}
      {:error, reason} -> {:error, reason}
    end
  end

  def current_budget do
    today = Date.utc_today()
    effective_month = Date.beginning_of_month(today)

    HouseholdBudget.base_query()
    |> HouseholdBudget.for_scope(%{})
    |> where([household_budget: b], b.effective_month == ^effective_month)
    |> order_by([household_budget: b], desc: b.inserted_at)
    |> limit(1)
    |> Repo.one()
  end
end
