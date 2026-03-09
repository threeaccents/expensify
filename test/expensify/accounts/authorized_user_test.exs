defmodule Expensify.Accounts.AuthorizedUserTest do
  use Expensify.DataCase, async: true

  alias Expensify.Accounts.AuthorizedUser

  describe "changeset/2" do
    test "valid changeset with required fields" do
      attrs = %{name: "Alice", phone_number: "+15551234567", role: "admin"}
      changeset = AuthorizedUser.changeset(%AuthorizedUser{}, attrs)
      assert changeset.valid?
    end

    test "valid changeset with role member" do
      attrs = %{name: "Bob", phone_number: "+50512345678", role: "member"}
      changeset = AuthorizedUser.changeset(%AuthorizedUser{}, attrs)
      assert changeset.valid?
    end

    test "invalid phone number returns error" do
      attrs = %{name: "Alice", phone_number: "15551234567", role: "admin"}
      changeset = AuthorizedUser.changeset(%AuthorizedUser{}, attrs)
      refute changeset.valid?
      assert "must be in E.164 format" in errors_on(changeset).phone_number
    end

    test "invalid role returns error" do
      attrs = %{name: "Alice", phone_number: "+15551234567", role: "superuser"}
      changeset = AuthorizedUser.changeset(%AuthorizedUser{}, attrs)
      refute changeset.valid?
      assert "is invalid" in errors_on(changeset).role
    end

    test "missing required fields returns errors" do
      changeset = AuthorizedUser.changeset(%AuthorizedUser{}, %{})
      refute changeset.valid?
      assert "can't be blank" in errors_on(changeset).name
      assert "can't be blank" in errors_on(changeset).phone_number
      assert "can't be blank" in errors_on(changeset).role
    end
  end
end
