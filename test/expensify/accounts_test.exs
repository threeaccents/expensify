defmodule Expensify.AccountsTest do
  use Expensify.DataCase, async: true

  import ExpensifyTest.ContextFactory

  alias Expensify.Accounts

  describe "get_authorized_user_by_phone/1" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, phone_number: "+15055551234", name: "Alice", role: "admin")
    end

    test "returns user when phone matches", ctx do
      assert {:ok, user} = Accounts.get_authorized_user_by_phone(ctx.user.phone_number)
      assert user.id == ctx.user.id
    end

    test "returns :not_found when phone does not match" do
      assert {:error, :not_found} = Accounts.get_authorized_user_by_phone("+19999999999")
    end
  end

  describe "list_authorized_users/0" do
    setup ctx do
      ctx
      |> add_authorized_user(:user1, phone_number: "+15055551111", name: "Alice", role: "admin")
      |> add_authorized_user(:user2, phone_number: "+15055552222", name: "Bob", role: "member")
    end

    test "returns all users", ctx do
      users = Accounts.list_authorized_users()
      ids = Enum.map(users, & &1.id)
      assert ctx.user1.id in ids
      assert ctx.user2.id in ids
    end
  end

  describe "create_authorized_user/1" do
    test "creates user with valid params" do
      params = %{name: "Carol", phone_number: "+15055553333", role: "member"}
      assert {:ok, user} = Accounts.create_authorized_user(params)
      assert user.name == "Carol"
      assert user.phone_number == "+15055553333"
    end

    test "returns error changeset with invalid params" do
      assert {:error, changeset} = Accounts.create_authorized_user(%{name: "Carol"})
      refute changeset.valid?
    end
  end

  describe "update_authorized_user/2" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, phone_number: "+15055554444", name: "Dave", role: "member")
    end

    test "updates user with valid params", ctx do
      assert {:ok, updated} = Accounts.update_authorized_user(ctx.user, %{name: "David"})
      assert updated.name == "David"
    end

    test "returns error changeset with invalid params", ctx do
      assert {:error, changeset} = Accounts.update_authorized_user(ctx.user, %{role: "invalid"})
      refute changeset.valid?
    end
  end
end
