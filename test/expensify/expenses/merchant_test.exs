defmodule Expensify.Merchants.MerchantTest do
  use Expensify.DataCase, async: true

  alias Expensify.Merchants.Merchant
  alias Expensify.Repo

  describe "changeset/2" do
    test "valid changeset with name" do
      changeset = Merchant.changeset(%Merchant{}, %{name: "El Tucan"})
      assert changeset.valid?
    end

    test "missing name returns error" do
      changeset = Merchant.changeset(%Merchant{}, %{})
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).name
    end

    test "name is normalized to trimmed lowercase" do
      changeset = Merchant.changeset(%Merchant{}, %{name: "  El Tucan  "})
      assert changeset.valid?
      assert Ecto.Changeset.get_field(changeset, :name) == "el tucan"
    end

    test "duplicate normalized name returns error" do
      {:ok, _} = Repo.insert(Merchant.changeset(%Merchant{}, %{name: "La Cantina"}))

      {:error, changeset} = Repo.insert(Merchant.changeset(%Merchant{}, %{name: "La Cantina"}))
      assert "has already been taken" in errors_on(changeset).name
    end

    test "duplicate with different casing is also caught after normalization" do
      {:ok, _} = Repo.insert(Merchant.changeset(%Merchant{}, %{name: "Surfer Bar"}))

      {:error, changeset} = Repo.insert(Merchant.changeset(%Merchant{}, %{name: "SURFER BAR"}))
      assert "has already been taken" in errors_on(changeset).name
    end
  end
end
