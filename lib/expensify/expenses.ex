defmodule Expensify.Expenses do
  import Ecto.Query

  alias Expensify.Expenses.Actions.LogExpense
  alias Expensify.Expenses.Actions.QueryExpenses
  alias Expensify.Expenses.Actions.UpdateExpense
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

  def update_expense(expense, params) do
    case UpdateExpense.perform(%{expense: expense, params: params}) do
      {:ok, token} ->
        preloaded = Repo.preload(token.updated_expense, [:merchant, :category, :logged_by])
        {:ok, preloaded}

      {:error, reason} ->
        {:error, reason}
    end
  end

  def get_expense!(id) do
    Expense.base_query()
    |> Expense.for_scope(%{})
    |> where([expense: e], e.id == ^id)
    |> Repo.one!()
    |> Repo.preload([:merchant, :category, :logged_by])
  end

  def list_expenses(opts \\ []) do
    page = Keyword.get(opts, :page, 1)
    page_size = Keyword.get(opts, :page_size, 20)
    offset = (page - 1) * page_size
    filters = Keyword.drop(opts, [:page, :page_size])

    Expense.base_query()
    |> Expense.for_scope(%{})
    |> apply_filters(filters)
    |> order_by([expense: e], desc: e.occurred_at)
    |> limit(^page_size)
    |> offset(^offset)
    |> Repo.all()
    |> Repo.preload([:merchant, :category, :logged_by])
  end

  def count_expenses(opts \\ []) do
    filters = Keyword.drop(opts, [:page, :page_size])

    Expense.base_query()
    |> Expense.for_scope(%{})
    |> apply_filters(filters)
    |> select([expense: e], count(e.id))
    |> Repo.one()
  end

  def list_categories do
    Category.base_query()
    |> Category.for_scope(%{})
    |> select([category: c], %{id: c.id, name: c.name, emoji: c.emoji})
    |> Repo.all()
  end

  def list_recent_expenses(limit \\ 20) do
    Expense.base_query()
    |> Expense.for_scope(%{})
    |> order_by([expense: e], desc: e.occurred_at)
    |> limit(^limit)
    |> Repo.all()
    |> Repo.preload([:merchant, :category, :logged_by])
  end

  defp apply_filters(query, opts) do
    query
    |> maybe_filter_start_date(Keyword.get(opts, :start_date))
    |> maybe_filter_end_date(Keyword.get(opts, :end_date))
    |> maybe_filter_category(Keyword.get(opts, :category_id))
    |> maybe_filter_user(Keyword.get(opts, :user_id))
    |> maybe_filter_source(Keyword.get(opts, :source))
  end

  defp maybe_filter_start_date(query, nil), do: query
  defp maybe_filter_start_date(query, ""), do: query

  defp maybe_filter_start_date(query, date) when is_binary(date) do
    case Date.from_iso8601(date) do
      {:ok, d} ->
        start_dt = DateTime.new!(d, ~T[00:00:00], "Etc/UTC")
        where(query, [expense: e], e.occurred_at >= ^start_dt)

      _ ->
        query
    end
  end

  defp maybe_filter_end_date(query, nil), do: query
  defp maybe_filter_end_date(query, ""), do: query

  defp maybe_filter_end_date(query, date) when is_binary(date) do
    case Date.from_iso8601(date) do
      {:ok, d} ->
        end_dt = DateTime.new!(d, ~T[23:59:59], "Etc/UTC")
        where(query, [expense: e], e.occurred_at <= ^end_dt)

      _ ->
        query
    end
  end

  defp maybe_filter_category(query, nil), do: query
  defp maybe_filter_category(query, ""), do: query

  defp maybe_filter_category(query, id) do
    where(query, [expense: e], e.category_id == ^id)
  end

  defp maybe_filter_user(query, nil), do: query
  defp maybe_filter_user(query, ""), do: query

  defp maybe_filter_user(query, id) do
    where(query, [expense: e], e.logged_by_user_id == ^id)
  end

  defp maybe_filter_source(query, nil), do: query
  defp maybe_filter_source(query, ""), do: query

  defp maybe_filter_source(query, source) do
    where(query, [expense: e], e.source == ^source)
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
