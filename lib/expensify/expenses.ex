defmodule Expensify.Expenses do
  alias Expensify.Expenses.Actions.LogExpense

  def log_expense(params) do
    case LogExpense.perform(params) do
      {:ok, token} -> {:ok, token.expense}
      {:error, reason} -> {:error, reason}
    end
  end
end
