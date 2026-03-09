defmodule Expensify.BudgetTest do
  use Expensify.DataCase, async: false

  import ExpensifyTest.ContextFactory

  alias Expensify.Budget

  describe "update/1" do
    test "computes safe_to_spend as income minus savings_goal" do
      params = %{
        monthly_income_usd: Decimal.new("3000.00"),
        monthly_savings_goal_usd: Decimal.new("500.00")
      }

      assert {:ok, budget} = Budget.update(params)
      assert Decimal.equal?(budget.monthly_income_usd, Decimal.new("3000.00"))
      assert Decimal.equal?(budget.monthly_savings_goal_usd, Decimal.new("500.00"))
      assert Decimal.equal?(budget.safe_to_spend_usd, Decimal.new("2500.00"))
      assert budget.effective_month == Date.beginning_of_month(Date.utc_today())
    end

    test "broadcast fires on update" do
      Phoenix.PubSub.subscribe(Expensify.PubSub, "budget:updated")

      params = %{
        monthly_income_usd: Decimal.new("4000.00"),
        monthly_savings_goal_usd: Decimal.new("1000.00")
      }

      assert {:ok, budget} = Budget.update(params)
      assert_receive {:budget_updated, ^budget}
    end

    test "returns error when monthly_income_usd is missing" do
      params = %{monthly_savings_goal_usd: Decimal.new("500.00")}

      assert {:error, {:missing_param, :monthly_income_usd}} = Budget.update(params)
    end

    test "returns error when monthly_savings_goal_usd is missing" do
      params = %{monthly_income_usd: Decimal.new("3000.00")}

      assert {:error, {:missing_param, :monthly_savings_goal_usd}} = Budget.update(params)
    end

    test "returns error when monthly_income_usd is zero or negative" do
      params = %{
        monthly_income_usd: Decimal.new("0"),
        monthly_savings_goal_usd: Decimal.new("500.00")
      }

      assert {:error, {:invalid_param, :monthly_income_usd, _}} = Budget.update(params)
    end

    test "recalculates month status with existing expenses", ctx do
      _ctx =
        ctx
        |> add_authorized_user(:user, phone_number: "+15550005678")
        |> add_expense(:expense,
          logged_by: :user,
          amount_usd: Decimal.new("200.00"),
          amount_original: Decimal.new("200.00"),
          original_currency: "USD",
          occurred_at: DateTime.utc_now()
        )

      params = %{
        monthly_income_usd: Decimal.new("3000.00"),
        monthly_savings_goal_usd: Decimal.new("500.00")
      }

      assert {:ok, budget} = Budget.update(params)
      assert Decimal.equal?(budget.safe_to_spend_usd, Decimal.new("2500.00"))
    end
  end
end
