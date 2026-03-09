defmodule Expensify.Expenses.Actions.QueryExpenses do
  use Banzai

  import Ecto.Query

  alias Expensify.Accounts.AuthorizedUser
  alias Expensify.Expenses.Expense
  alias Expensify.Repo

  @valid_aggregations ~w(sum count avg)

  @primary_key false
  embedded_schema do
    field :start_date, :utc_datetime
    field :end_date, :utc_datetime
    field :category_id, :string
    field :merchant_id, :string
    field :aggregation, :string
    field :phone_number, :string
    field :query, :map
    field :raw_result, :map
    field :result, :map
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&validate_params/1)
    |> step(&build_query/1)
    |> step(&execute_query/1)
    |> step(&format_result/1)
    |> run()
  end

  defp validate_params(token) do
    cond do
      token.aggregation not in @valid_aggregations ->
        {:error,
         {:invalid_aggregation, "must be one of: #{Enum.join(@valid_aggregations, ", ")}"}}

      is_nil(token.start_date) ->
        {:error, {:missing_param, "start_date is required"}}

      is_nil(token.end_date) ->
        {:error, {:missing_param, "end_date is required"}}

      true ->
        {:ok, token}
    end
  end

  defp build_query(token) do
    query =
      Expense.base_query()
      |> Expense.for_scope(%{})
      |> where([expense: e], e.occurred_at >= ^token.start_date)
      |> where([expense: e], e.occurred_at <= ^token.end_date)

    query =
      if token.category_id do
        where(query, [expense: e], e.category_id == ^token.category_id)
      else
        query
      end

    query =
      if token.merchant_id do
        where(query, [expense: e], e.merchant_id == ^token.merchant_id)
      else
        query
      end

    query =
      if token.phone_number do
        query
        |> join(:inner, [expense: e], u in AuthorizedUser,
          on: u.id == e.logged_by_user_id,
          as: :user
        )
        |> where([user: u], u.phone_number == ^token.phone_number)
      else
        query
      end

    {:ok, %{token | query: query}}
  end

  defp execute_query(token) do
    query = token.query

    record_count = Repo.one(select(query, [expense: e], count(e.id))) || 0

    aggregate_value =
      case token.aggregation do
        "sum" ->
          Repo.one(select(query, [expense: e], sum(e.amount_usd))) || Decimal.new("0")

        "count" ->
          record_count

        "avg" ->
          Repo.one(select(query, [expense: e], avg(e.amount_usd)))
      end

    {:ok, %{token | raw_result: %{aggregate_value: aggregate_value, record_count: record_count}}}
  end

  defp format_result(token) do
    %{aggregate_value: value, record_count: count} = token.raw_result

    result = %{
      total: value,
      currency: "USD",
      record_count: count
    }

    {:ok, %{token | result: result}}
  end
end
