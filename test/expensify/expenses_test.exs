defmodule Expensify.ExpensesTest do
  use Expensify.DataCase, async: false

  import ExpensifyTest.ContextFactory

  alias Expensify.Expenses

  describe "log_expense/1" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, phone_number: "+15550001234")
      |> add_category(:category, name: "Food")
      |> add_merchant(:merchant, name: "el tucan", category: :category)
    end

    test "stores USD expense at 1:1 without exchange rate", ctx do
      params = %{
        merchant_name: "el tucan",
        amount: Decimal.new("12.50"),
        currency: "USD",
        phone_number: ctx.user.phone_number,
        notes: "lunch",
        occurred_at: DateTime.utc_now()
      }

      assert {:ok, expense} = Expenses.log_expense(params)
      assert Decimal.equal?(expense.amount_usd, Decimal.new("12.50"))
      assert Decimal.equal?(expense.amount_original, Decimal.new("12.50"))
      assert expense.original_currency == "USD"
      assert expense.exchange_rate_used == nil
      assert expense.source == "whatsapp"
    end

    test "stores NIO expense with USD conversion using cached rate", ctx do
      ctx =
        add_exchange_rate(ctx, :rate,
          from_currency: "NIO",
          to_currency: "USD",
          rate: Decimal.new("0.027"),
          fetched_at: DateTime.utc_now()
        )

      params = %{
        merchant_name: "el tucan",
        amount: Decimal.new("370.37"),
        currency: "NIO",
        phone_number: ctx.user.phone_number,
        occurred_at: DateTime.utc_now()
      }

      assert {:ok, expense} = Expenses.log_expense(params)
      assert Decimal.equal?(expense.amount_original, Decimal.new("370.37"))
      assert expense.original_currency == "NIO"
      assert expense.exchange_rate_used != nil
      expected_usd = Decimal.mult(Decimal.new("370.37"), Decimal.new("0.027"))
      assert Decimal.equal?(expense.amount_usd, expected_usd)
    end

    test "broadcasts expense_logged to expenses:new topic on success", ctx do
      Phoenix.PubSub.subscribe(Expensify.PubSub, "expenses:new")

      params = %{
        merchant_name: "el tucan",
        amount: Decimal.new("10.00"),
        currency: "USD",
        phone_number: ctx.user.phone_number,
        occurred_at: DateTime.utc_now()
      }

      assert {:ok, expense} = Expenses.log_expense(params)
      assert_receive {:expense_logged, received_expense}
      assert received_expense.id == expense.id
    end
  end

  describe "query_expenses/1" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, phone_number: "+15550009999")
      |> add_category(:food_category, name: "Food")
      |> add_category(:transport_category, name: "Transport")
      |> add_merchant(:merchant, name: "el tucan", category: :food_category)
    end

    test "returns sum for date range matching all expenses", ctx do
      now = DateTime.utc_now()
      start_of_month = %{now | day: 1, hour: 0, minute: 0, second: 0, microsecond: {0, 0}}

      ctx
      |> add_expense(:exp1,
        amount_usd: Decimal.new("10.00"),
        amount_original: Decimal.new("10.00"),
        original_currency: "USD",
        logged_by: :user,
        merchant: :merchant,
        category: :food_category,
        occurred_at: now
      )
      |> add_expense(:exp2,
        amount_usd: Decimal.new("25.50"),
        amount_original: Decimal.new("25.50"),
        original_currency: "USD",
        logged_by: :user,
        merchant: :merchant,
        category: :food_category,
        occurred_at: now
      )

      params = %{
        start_date: start_of_month,
        end_date: now,
        aggregation: "sum"
      }

      assert {:ok, result} = Expenses.query_expenses(params)
      assert result.currency == "USD"
      assert result.record_count == 2
      assert Decimal.equal?(result.total, Decimal.new("35.50"))
    end

    test "filters by category_id", ctx do
      now = DateTime.utc_now()
      start_of_month = %{now | day: 1, hour: 0, minute: 0, second: 0, microsecond: {0, 0}}

      ctx
      |> add_merchant(:bus_merchant, name: "metrobus", category: :transport_category)
      |> add_expense(:food_exp,
        amount_usd: Decimal.new("12.00"),
        amount_original: Decimal.new("12.00"),
        original_currency: "USD",
        logged_by: :user,
        merchant: :merchant,
        category: :food_category,
        occurred_at: now
      )
      |> add_expense(:transport_exp,
        amount_usd: Decimal.new("5.00"),
        amount_original: Decimal.new("5.00"),
        original_currency: "USD",
        logged_by: :user,
        merchant: :bus_merchant,
        category: :transport_category,
        occurred_at: now
      )

      params = %{
        start_date: start_of_month,
        end_date: now,
        aggregation: "sum",
        category_id: ctx.food_category.id
      }

      assert {:ok, result} = Expenses.query_expenses(params)
      assert result.record_count == 1
      assert Decimal.equal?(result.total, Decimal.new("12.00"))
    end

    test "returns count aggregation", ctx do
      now = DateTime.utc_now()
      start_of_month = %{now | day: 1, hour: 0, minute: 0, second: 0, microsecond: {0, 0}}

      ctx
      |> add_expense(:exp1,
        amount_usd: Decimal.new("10.00"),
        amount_original: Decimal.new("10.00"),
        original_currency: "USD",
        logged_by: :user,
        merchant: :merchant,
        category: :food_category,
        occurred_at: now
      )
      |> add_expense(:exp2,
        amount_usd: Decimal.new("20.00"),
        amount_original: Decimal.new("20.00"),
        original_currency: "USD",
        logged_by: :user,
        merchant: :merchant,
        category: :food_category,
        occurred_at: now
      )

      params = %{
        start_date: start_of_month,
        end_date: now,
        aggregation: "count"
      }

      assert {:ok, result} = Expenses.query_expenses(params)
      assert result.total == 2
      assert result.record_count == 2
    end

    test "returns error for invalid aggregation", _ctx do
      now = DateTime.utc_now()
      start_of_month = %{now | day: 1, hour: 0, minute: 0, second: 0, microsecond: {0, 0}}

      params = %{
        start_date: start_of_month,
        end_date: now,
        aggregation: "invalid"
      }

      assert {:error, {:invalid_aggregation, _msg}} = Expenses.query_expenses(params)
    end
  end
end
