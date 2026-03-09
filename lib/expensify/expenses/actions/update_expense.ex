defmodule Expensify.Expenses.Actions.UpdateExpense do
  use Banzai

  alias Expensify.Expenses.Expense
  alias Expensify.Repo

  @primary_key false
  embedded_schema do
    field :expense, :map
    field :params, :map
    field :updated_expense, :map
  end

  def perform(%{expense: _expense, params: _params} = input) do
    %__MODULE__{}
    |> new(input)
    |> step(&validate_params/1)
    |> step(&update_expense/1)
    |> run()
  end

  defp validate_params(token) do
    changeset = Expense.changeset(token.expense, token.params)

    if changeset.valid? do
      {:ok, token}
    else
      {:error, changeset}
    end
  end

  defp update_expense(token) do
    changeset = Expense.changeset(token.expense, token.params)

    case Repo.update(changeset) do
      {:ok, expense} -> {:ok, %{token | updated_expense: expense}}
      {:error, changeset} -> {:error, changeset}
    end
  end
end
