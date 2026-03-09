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
end
