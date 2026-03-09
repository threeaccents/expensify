defmodule Expensify.Expenses.Actions.LogExpense do
  use Banzai

  import Ecto.Query

  alias Expensify.Accounts
  alias Expensify.Budget.Actions.CheckBudgetAlerts
  alias Expensify.Currency
  alias Expensify.Expenses.Expense
  alias Expensify.Merchants.Merchant
  alias Expensify.Repo

  @primary_key false
  embedded_schema do
    field :merchant_name, :string
    field :amount, :decimal
    field :currency, :string
    field :phone_number, :string
    field :notes, :string
    field :occurred_at, :utc_datetime
    field :amount_usd, :decimal
    field :exchange_rate, :decimal
    field :category_id, :string
    field :merchant, :map
    field :expense, :map
    field :confirmation_string, :string
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&resolve_merchant/1)
    |> step(&resolve_category/1)
    |> step(&convert_currency/1)
    |> step(&persist_expense/1)
    |> step(&broadcast_to_dashboard/1)
    |> step(&return_confirmation_string/1)
    |> step(&check_budget_alerts/1)
    |> run()
  end

  defp resolve_merchant(token) do
    normalized = token.merchant_name |> String.trim() |> String.downcase()

    query =
      Merchant.base_query()
      |> Merchant.for_scope(%{})
      |> where([merchant: m], m.name == ^normalized)

    case Repo.one(query) do
      nil ->
        changeset = Merchant.changeset(%Merchant{}, %{name: normalized})

        case Repo.insert(changeset) do
          {:ok, merchant} -> {:ok, %{token | merchant: merchant}}
          {:error, changeset} -> {:error, changeset}
        end

      merchant ->
        {:ok, %{token | merchant: merchant}}
    end
  end

  defp resolve_category(token) do
    merchant = token.merchant
    category_id = if is_map(merchant), do: Map.get(merchant, :category_id), else: nil
    {:ok, %{token | category_id: category_id}}
  end

  defp convert_currency(%{currency: "USD"} = token) do
    {:ok, %{token | amount_usd: token.amount, exchange_rate: nil}}
  end

  defp convert_currency(token) do
    case Currency.current_rate(token.currency, "USD") do
      {:ok, rate} ->
        amount_usd = Decimal.mult(token.amount, rate)
        {:ok, %{token | amount_usd: amount_usd, exchange_rate: rate}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp persist_expense(token) do
    case Accounts.get_authorized_user_by_phone(token.phone_number) do
      {:ok, user} ->
        merchant = token.merchant
        occurred_at = token.occurred_at || DateTime.utc_now()

        changeset =
          Expense.changeset(%Expense{}, %{
            amount_usd: token.amount_usd,
            amount_original: token.amount,
            original_currency: token.currency,
            exchange_rate_used: token.exchange_rate,
            merchant_id: merchant.id,
            category_id: token.category_id,
            logged_by_user_id: user.id,
            source: "whatsapp",
            notes: token.notes,
            occurred_at: occurred_at
          })

        case Repo.insert(changeset) do
          {:ok, expense} -> {:ok, %{token | expense: expense}}
          {:error, changeset} -> {:error, changeset}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp broadcast_to_dashboard(token) do
    Phoenix.PubSub.broadcast(Expensify.PubSub, "expenses:new", {:expense_logged, token.expense})
    {:ok, token}
  end

  defp check_budget_alerts(token) do
    case CheckBudgetAlerts.perform(%{confirmation_string: token.confirmation_string}) do
      {:ok, result} -> {:ok, %{token | confirmation_string: result.confirmation_string}}
      {:error, _reason} -> {:ok, token}
    end
  end

  defp return_confirmation_string(token) do
    expense = token.expense
    merchant = token.merchant
    amount = expense.amount_usd |> Decimal.round(2) |> Decimal.to_string()

    confirmation =
      if token.currency == "USD" do
        "Logged $#{amount} at #{merchant.name}"
      else
        original = expense.amount_original |> Decimal.round(2) |> Decimal.to_string()
        "Logged #{token.currency} #{original} = $#{amount} USD at #{merchant.name}"
      end

    {:ok, %{token | confirmation_string: confirmation}}
  end
end
