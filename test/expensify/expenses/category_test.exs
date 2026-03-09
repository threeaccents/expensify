defmodule Expensify.Expenses.CategoryTest do
  use Expensify.DataCase, async: true

  import ExpensifyTest.ContextFactory

  alias Expensify.Expenses.Category

  describe "changeset/2" do
    test "valid changeset with name" do
      changeset = Category.changeset(%Category{}, %{name: "Food"})
      assert changeset.valid?
    end

    test "valid changeset with all fields" do
      changeset =
        Category.changeset(%Category{}, %{
          name: "Food",
          emoji: "🍽️",
          color: "#EF4444",
          is_system: true
        })

      assert changeset.valid?
    end

    test "missing name returns error" do
      changeset = Category.changeset(%Category{}, %{})
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).name
    end

    test "duplicate name returns changeset error", ctx do
      add_category(ctx, :existing, name: "Groceries")

      {:error, changeset} = Repo.insert(Category.changeset(%Category{}, %{name: "Groceries"}))
      assert "has already been taken" in errors_on(changeset).name
    end
  end
end
