defmodule Expensify.Budget.Actions.UpdateBudget do
  use Banzai

  import Ecto.Query

  alias Expensify.Budget.HouseholdBudget
  alias Expensify.Expenses.Expense
  alias Expensify.Repo

  @primary_key false
  embedded_schema do
    field :monthly_income_usd, :decimal
    field :monthly_savings_goal_usd, :decimal
    field :budget, :map
    field :month_status, :map
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&validate_params/1)
    |> step(&persist_budget/1)
    |> step(&recalculate_month_status/1)
    |> step(&broadcast/1)
    |> run()
  end

  defp validate_params(token) do
    income = token.monthly_income_usd
    savings_goal = token.monthly_savings_goal_usd

    cond do
      is_nil(income) ->
        {:error, {:missing_param, :monthly_income_usd}}

      is_nil(savings_goal) ->
        {:error, {:missing_param, :monthly_savings_goal_usd}}

      Decimal.compare(income, Decimal.new(0)) != :gt ->
        {:error, {:invalid_param, :monthly_income_usd, "must be greater than 0"}}

      Decimal.compare(savings_goal, Decimal.new(0)) == :lt ->
        {:error,
         {:invalid_param, :monthly_savings_goal_usd, "must be greater than or equal to 0"}}

      true ->
        {:ok, token}
    end
  end

  defp persist_budget(token) do
    income = token.monthly_income_usd
    savings_goal = token.monthly_savings_goal_usd
    safe_to_spend = Decimal.sub(income, savings_goal)
    effective_month = Date.beginning_of_month(Date.utc_today())

    changeset =
      HouseholdBudget.changeset(%HouseholdBudget{}, %{
        monthly_income_usd: income,
        monthly_savings_goal_usd: savings_goal,
        safe_to_spend_usd: safe_to_spend,
        effective_month: effective_month
      })

    case Repo.insert(changeset) do
      {:ok, budget} -> {:ok, %{token | budget: budget}}
      {:error, changeset} -> {:error, changeset}
    end
  end

  defp recalculate_month_status(token) do
    budget = token.budget
    today = Date.utc_today()
    month_start = DateTime.new!(Date.beginning_of_month(today), ~T[00:00:00], "Etc/UTC")
    month_end = DateTime.new!(Date.end_of_month(today), ~T[23:59:59], "Etc/UTC")

    total_spent =
      Expense.base_query()
      |> Expense.for_scope(%{})
      |> where([expense: e], e.occurred_at >= ^month_start)
      |> where([expense: e], e.occurred_at <= ^month_end)
      |> select([expense: e], coalesce(sum(e.amount_usd), 0))
      |> Repo.one()

    total_spent = total_spent || Decimal.new(0)
    safe_to_spend = budget.safe_to_spend_usd
    remaining = Decimal.sub(safe_to_spend, total_spent)
    over_budget = Decimal.compare(remaining, Decimal.new(0)) == :lt

    month_status = %{
      total_spent: total_spent,
      safe_to_spend: safe_to_spend,
      remaining: remaining,
      over_budget: over_budget
    }

    {:ok, %{token | month_status: month_status}}
  end

  defp broadcast(token) do
    Phoenix.PubSub.broadcast(Expensify.PubSub, "budget:updated", {:budget_updated, token.budget})
    {:ok, token}
  end
end
