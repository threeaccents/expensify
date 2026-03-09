defmodule Expensify.MerchantsTest do
  use Expensify.DataCase, async: false

  alias Expensify.Merchants

  describe "save_category/2" do
    test "creates new merchant and category when neither exists" do
      assert {:ok, merchant} = Merchants.save_category("El Tucan", "Food")
      assert merchant.name == "el tucan"
      assert merchant.category_id != nil
    end

    test "reuses existing category when category already exists" do
      {:ok, first_merchant} = Merchants.save_category("Pali", "Groceries")
      {:ok, second_merchant} = Merchants.save_category("La Colonia", "Groceries")

      assert first_merchant.category_id == second_merchant.category_id
    end

    test "updates merchant category when merchant already exists" do
      {:ok, merchant_v1} = Merchants.save_category("Comedor Rosa", "Food")
      {:ok, merchant_v2} = Merchants.save_category("Comedor Rosa", "Entertainment")

      assert merchant_v1.id == merchant_v2.id
      assert merchant_v1.category_id != merchant_v2.category_id
    end

    test "normalizes merchant name to lowercase" do
      assert {:ok, merchant} = Merchants.save_category("EL TUCAN", "Food")
      assert merchant.name == "el tucan"
    end

    test "normalizes merchant name and matches existing merchant regardless of casing" do
      {:ok, original} = Merchants.save_category("Supermercado", "Groceries")
      {:ok, updated} = Merchants.save_category("SUPERMERCADO", "Food")

      assert original.id == updated.id
    end
  end
end
