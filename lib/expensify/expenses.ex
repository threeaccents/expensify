defmodule Expensify.Expenses do
  import Ecto.Query

  alias Expensify.Expenses.Actions.LogExpense
  alias Expensify.Expenses.Actions.QueryExpenses
  alias Expensify.Expenses.Category
  alias Expensify.Expenses.Expense
  alias Expensify.Repo

  def log_expense(params) do
    case LogExpense.perform(params) do
      {:ok, token} -> {:ok, token.expense}
      {:error, reason} -> {:error, reason}
    end
  end

  def query_expenses(params) do
    case QueryExpenses.perform(params) do
      {:ok, token} -> {:ok, token.result}
      {:error, reason} -> {:error, reason}
    end
  end

  def list_recent_expenses(limit \\ 20) do
    Expense.base_query()
    |> Expense.for_scope(%{})
    |> order_by([expense: e], desc: e.occurred_at)
    |> limit(^limit)
    |> Repo.all()
    |> Repo.preload([:merchant, :category, :logged_by])
  end

  def category_breakdown(start_date, end_date) do
    Expense.base_query()
    |> Expense.for_scope(%{})
    |> join(:left, [expense: e], c in Category, on: c.id == e.category_id, as: :category)
    |> where([expense: e], e.occurred_at >= ^start_date)
    |> where([expense: e], e.occurred_at <= ^end_date)
    |> group_by([expense: e, category: c], [e.category_id, c.name, c.emoji])
    |> select([expense: e, category: c], %{
      category_id: e.category_id,
      name: c.name,
      emoji: c.emoji,
      total: sum(e.amount_usd),
      count: count(e.id)
    })
    |> order_by([expense: e], desc: sum(e.amount_usd))
    |> Repo.all()
  end
end
