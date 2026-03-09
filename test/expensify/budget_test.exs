defmodule Expensify.BudgetTest do
  use Expensify.DataCase, async: false

  import Ecto.Query
  import ExpensifyTest.ContextFactory

  alias Expensify.Budget
  alias Expensify.Budget.BudgetAlert
  alias Expensify.Expenses
  alias Expensify.Repo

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

  describe "check_budget_alerts via log_expense" do
    setup do
      Application.put_env(:expensify, :twilio,
        account_sid: "AC_test_sid",
        auth_token: "test_token",
        from_number: "+15550000000"
      )

      Req.Test.stub(:twilio_stub, fn conn ->
        Req.Test.json(conn, %{"sid" => "SM_test123", "status" => "queued"})
      end)

      Application.put_env(:expensify, :req_twilio_plug, {Req.Test, :twilio_stub})

      on_exit(fn ->
        Application.delete_env(:expensify, :twilio)
        Application.delete_env(:expensify, :req_twilio_plug)
      end)

      :ok
    end

    setup ctx do
      ctx
      |> add_authorized_user(:user, phone_number: "+15550001111")
      |> add_household_budget(:budget,
        monthly_income_usd: Decimal.new("110.00"),
        monthly_savings_goal_usd: Decimal.new("10.00"),
        safe_to_spend_usd: Decimal.new("100.00"),
        effective_month: Date.beginning_of_month(Date.utc_today())
      )
    end

    test "80% threshold fires once when spending reaches 80%", ctx do
      params = %{
        merchant_name: "supermarket",
        amount: Decimal.new("80.00"),
        currency: "USD",
        phone_number: ctx.user.phone_number,
        occurred_at: DateTime.utc_now()
      }

      assert {:ok, _expense} = Expenses.log_expense(params)

      alerts =
        BudgetAlert.base_query()
        |> BudgetAlert.for_scope(%{})
        |> where([budget_alert: a], a.alert_type == "80_percent")
        |> Repo.all()

      assert length(alerts) == 1
    end

    test "second expense at same threshold does not re-fire 80% alert", ctx do
      params_first = %{
        merchant_name: "supermarket",
        amount: Decimal.new("80.00"),
        currency: "USD",
        phone_number: ctx.user.phone_number,
        occurred_at: DateTime.utc_now()
      }

      assert {:ok, _} = Expenses.log_expense(params_first)

      params_second = %{
        merchant_name: "supermarket",
        amount: Decimal.new("5.00"),
        currency: "USD",
        phone_number: ctx.user.phone_number,
        occurred_at: DateTime.utc_now()
      }

      assert {:ok, _} = Expenses.log_expense(params_second)

      alerts =
        BudgetAlert.base_query()
        |> BudgetAlert.for_scope(%{})
        |> where([budget_alert: a], a.alert_type == "80_percent")
        |> Repo.all()

      assert length(alerts) == 1
    end

    test "over-budget text is appended to confirmation string", ctx do
      ctx
      |> add_expense(:expense,
        logged_by: :user,
        amount_usd: Decimal.new("110.00"),
        amount_original: Decimal.new("110.00"),
        original_currency: "USD",
        occurred_at: DateTime.utc_now()
      )

      assert {:ok, token} =
               Expensify.Budget.Actions.CheckBudgetAlerts.perform(%{
                 confirmation_string: "Logged $110.00 at supermarket"
               })

      assert String.contains?(token.confirmation_string, "over budget")
    end
  end
end
