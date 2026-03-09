defmodule Expensify.Expenses.ExpenseTest do
  use Expensify.DataCase, async: true

  alias Expensify.Expenses.Expense

  @valid_attrs %{
    amount_usd: Decimal.new("10.00"),
    amount_original: Decimal.new("10.00"),
    original_currency: "USD",
    source: "whatsapp",
    occurred_at: ~U[2026-03-09 00:00:00Z],
    logged_by_user_id: Ecto.UUID.generate()
  }

  describe "changeset/2" do
    test "valid changeset with required fields" do
      changeset = Expense.changeset(%Expense{}, @valid_attrs)
      assert changeset.valid?
    end

    test "missing required fields returns errors" do
      changeset = Expense.changeset(%Expense{}, %{})
      refute changeset.valid?

      errors = errors_on(changeset)
      assert "can't be blank" in errors.amount_usd
      assert "can't be blank" in errors.amount_original
      assert "can't be blank" in errors.original_currency
      assert "can't be blank" in errors.source
      assert "can't be blank" in errors.occurred_at
      assert "can't be blank" in errors.logged_by_user_id
    end

    test "invalid source returns error" do
      changeset = Expense.changeset(%Expense{}, Map.put(@valid_attrs, :source, "sms"))
      refute changeset.valid?
      assert "is invalid" in errors_on(changeset).source
    end

    test "valid sources are accepted" do
      for source <- ~w(whatsapp email manual recurring) do
        changeset = Expense.changeset(%Expense{}, Map.put(@valid_attrs, :source, source))
        assert changeset.valid?, "expected source #{source} to be valid"
      end
    end
  end
end
