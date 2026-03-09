defmodule Expensify.Budget.Actions.CheckBudgetAlerts do
  use Banzai

  import Ecto.Query

  alias Expensify.Accounts
  alias Expensify.Budget.BudgetAlert
  alias Expensify.Budget.HouseholdBudget
  alias Expensify.Expenses.Expense
  alias Expensify.Notifications.Twilio
  alias Expensify.Repo

  @thresholds ["80_percent", "500_remaining", "250_remaining"]

  @primary_key false
  embedded_schema do
    field :confirmation_string, :string
    field :budget, :map
    field :total_spent, :decimal
    field :remaining, :decimal
    field :percent_used, :decimal
    field :alerts_to_send, {:array, :string}
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&fetch_budget/1)
    |> step(&calculate_remaining/1)
    |> step(&check_thresholds/1)
    |> step(&send_alerts/1)
    |> step(&log_alert/1)
    |> step(&append_to_confirmation/1)
    |> run()
  end

  defp fetch_budget(token) do
    today = Date.utc_today()
    effective_month = Date.beginning_of_month(today)

    budget =
      HouseholdBudget.base_query()
      |> HouseholdBudget.for_scope(%{})
      |> where([household_budget: b], b.effective_month == ^effective_month)
      |> order_by([household_budget: b], desc: b.inserted_at)
      |> limit(1)
      |> Repo.one()

    {:ok, %{token | budget: budget}}
  end

  defp calculate_remaining(%{budget: nil} = token) do
    {:ok,
     %{token | total_spent: Decimal.new(0), remaining: nil, percent_used: nil, alerts_to_send: []}}
  end

  defp calculate_remaining(token) do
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

    percent_used =
      if Decimal.compare(safe_to_spend, Decimal.new(0)) == :gt do
        Decimal.mult(Decimal.div(total_spent, safe_to_spend), Decimal.new(100))
      else
        Decimal.new(0)
      end

    {:ok, %{token | total_spent: total_spent, remaining: remaining, percent_used: percent_used}}
  end

  defp check_thresholds(%{budget: nil} = token) do
    {:ok, %{token | alerts_to_send: []}}
  end

  defp check_thresholds(token) do
    budget = token.budget
    effective_month = budget.effective_month
    remaining = token.remaining
    percent_used = token.percent_used

    sent_alerts =
      BudgetAlert.base_query()
      |> BudgetAlert.for_scope(%{})
      |> where([budget_alert: a], a.effective_month == ^effective_month)
      |> select([budget_alert: a], a.alert_type)
      |> Repo.all()

    alerts_to_send =
      Enum.filter(@thresholds, fn threshold ->
        threshold not in sent_alerts and threshold_triggered?(threshold, percent_used, remaining)
      end)

    {:ok, %{token | alerts_to_send: alerts_to_send}}
  end

  defp threshold_triggered?("80_percent", percent_used, _remaining) do
    Decimal.compare(percent_used, Decimal.new(80)) != :lt
  end

  defp threshold_triggered?("500_remaining", _percent_used, remaining) do
    Decimal.compare(remaining, Decimal.new(500)) != :gt
  end

  defp threshold_triggered?("250_remaining", _percent_used, remaining) do
    Decimal.compare(remaining, Decimal.new(250)) != :gt
  end

  defp send_alerts(%{alerts_to_send: []} = token), do: {:ok, token}

  defp send_alerts(token) do
    users = Accounts.list_authorized_users()

    Enum.each(token.alerts_to_send, fn alert_type ->
      message = build_alert_message(alert_type, token)

      Enum.each(users, fn user ->
        Twilio.send_whatsapp(user.phone_number, message)
      end)
    end)

    {:ok, token}
  end

  defp log_alert(%{alerts_to_send: []} = token), do: {:ok, token}

  defp log_alert(token) do
    effective_month = token.budget.effective_month
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    Enum.each(token.alerts_to_send, fn alert_type ->
      changeset =
        BudgetAlert.changeset(%BudgetAlert{}, %{
          alert_type: alert_type,
          sent_at: now,
          effective_month: effective_month
        })

      Repo.insert!(changeset)
    end)

    {:ok, token}
  end

  defp append_to_confirmation(token) do
    remaining = token.remaining

    if remaining != nil and Decimal.compare(remaining, Decimal.new(0)) == :lt do
      over_amount = remaining |> Decimal.abs() |> Decimal.round(2) |> Decimal.to_string()
      alert_text = " ⚠️ You're $#{over_amount} over budget this month."
      confirmation = (token.confirmation_string || "") <> alert_text
      {:ok, %{token | confirmation_string: confirmation}}
    else
      {:ok, token}
    end
  end

  defp build_alert_message("80_percent", token) do
    spent = token.total_spent |> Decimal.round(2) |> Decimal.to_string()
    "Budget alert: 80% of your monthly budget has been used. $#{spent} spent so far."
  end

  defp build_alert_message("500_remaining", token) do
    remaining = token.remaining |> Decimal.round(2) |> Decimal.to_string()
    "Budget alert: Only $#{remaining} remaining in your monthly budget."
  end

  defp build_alert_message("250_remaining", token) do
    remaining = token.remaining |> Decimal.round(2) |> Decimal.to_string()
    "Budget alert: Only $#{remaining} remaining in your monthly budget."
  end
end
