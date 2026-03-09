defmodule ExpensifyTest.ModelFactory do
  use ExMachina.Ecto, repo: Expensify.Repo

  def authorized_user_factory do
    %Expensify.Accounts.AuthorizedUser{
      name: sequence("User"),
      phone_number: sequence(:phone_number, &"+1555000#{String.pad_leading("#{&1}", 4, "0")}"),
      role: "member",
      is_active: true
    }
  end

  def exchange_rate_factory do
    %Expensify.Currency.ExchangeRate{
      from_currency: "NIO",
      to_currency: "USD",
      rate: Decimal.new("0.027"),
      fetched_at: DateTime.utc_now()
    }
  end

  def category_factory do
    %Expensify.Expenses.Category{
      name: sequence("Category"),
      emoji: "🛒",
      color: "#FFFFFF",
      is_system: false
    }
  end

  def merchant_factory do
    %Expensify.Merchants.Merchant{
      name: sequence("merchant"),
      times_seen: 0
    }
  end

  def expense_factory do
    %Expensify.Expenses.Expense{
      amount_usd: Decimal.new("10.00"),
      amount_original: Decimal.new("10.00"),
      original_currency: "USD",
      source: "whatsapp",
      occurred_at: DateTime.utc_now()
    }
  end

  def otp_session_factory do
    %Expensify.Auth.OTPSession{
      phone_number: sequence(:phone_number, &"+1555000#{String.pad_leading("#{&1}", 4, "0")}"),
      otp_hash: Bcrypt.hash_pwd_salt("123456"),
      attempt_count: 0,
      expires_at: DateTime.add(DateTime.utc_now(), 600, :second) |> DateTime.truncate(:second)
    }
  end

  def household_budget_factory do
    income = Decimal.new("3000.00")
    savings_goal = Decimal.new("500.00")

    %Expensify.Budget.HouseholdBudget{
      monthly_income_usd: income,
      monthly_savings_goal_usd: savings_goal,
      safe_to_spend_usd: Decimal.sub(income, savings_goal),
      effective_month: Date.beginning_of_month(Date.utc_today())
    }
  end
end
