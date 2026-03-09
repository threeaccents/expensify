defmodule Expensify.Currency do
  alias Expensify.Currency.Actions.FetchExchangeRate

  def current_rate(from_currency, to_currency) do
    case FetchExchangeRate.perform(%{from_currency: from_currency, to_currency: to_currency}) do
      {:ok, token} -> {:ok, token.rate}
      {:error, reason} -> {:error, reason}
    end
  end
end
