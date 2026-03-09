defmodule Expensify.Expenses do
  alias Expensify.Expenses.Actions.LogExpense
  alias Expensify.Expenses.Actions.QueryExpenses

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
end
