defmodule ExpensifyWeb.UsersLiveTest do
  use ExpensifyWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import ExpensifyTest.ContextFactory

  defp logged_in_conn(conn, user) do
    conn
    |> Plug.Test.init_test_session(%{})
    |> put_session(:current_user_id, user.id)
  end

  describe "access control" do
    setup ctx do
      ctx
      |> add_authorized_user(:admin, role: "admin")
      |> add_authorized_user(:member, role: "member")
    end

    test "redirects to login when not authenticated", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/login"}}} = live(conn, ~p"/admin/users")
    end

    test "redirects non-admin to dashboard", %{conn: conn, member: member} do
      conn = logged_in_conn(conn, member)
      assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, ~p"/admin/users")
    end

    test "admin can access the users page", %{conn: conn, admin: admin} do
      conn = logged_in_conn(conn, admin)
      {:ok, _view, html} = live(conn, ~p"/admin/users")
      assert html =~ "Users"
      assert html =~ "Add User"
    end
  end

  describe "user list" do
    setup ctx do
      ctx
      |> add_authorized_user(:admin, role: "admin", name: "Admin User")
      |> add_authorized_user(:other, role: "member", name: "Other User")
    end

    test "shows existing users", %{conn: conn, admin: admin, other: other} do
      conn = logged_in_conn(conn, admin)
      {:ok, _view, html} = live(conn, ~p"/admin/users")

      assert html =~ admin.name
      assert html =~ other.name
    end
  end

  describe "add user" do
    setup ctx do
      ctx
      |> add_authorized_user(:admin, role: "admin")
    end

    test "admin can add a new user", %{conn: conn, admin: admin} do
      conn = logged_in_conn(conn, admin)
      {:ok, view, _html} = live(conn, ~p"/admin/users")

      html =
        view
        |> form("#add-user-form",
          add_user_form: %{
            name: "New User",
            phone_number: "+15055559999",
            role: "member"
          }
        )
        |> render_submit()

      assert html =~ "New User"
    end

    test "shows validation errors for invalid phone", %{conn: conn, admin: admin} do
      conn = logged_in_conn(conn, admin)
      {:ok, view, _html} = live(conn, ~p"/admin/users")

      html =
        view
        |> form("#add-user-form",
          add_user_form: %{
            name: "Bad Phone",
            phone_number: "not-a-phone",
            role: "member"
          }
        )
        |> render_submit()

      assert html =~ "E.164"
    end
  end

  describe "deactivate toggle" do
    setup ctx do
      ctx
      |> add_authorized_user(:admin, role: "admin")
      |> add_authorized_user(:target, role: "member", name: "Target User", is_active: true)
    end

    test "deactivate toggle updates user status", %{conn: conn, admin: admin, target: target} do
      conn = logged_in_conn(conn, admin)
      {:ok, view, html} = live(conn, ~p"/admin/users")

      assert html =~ "Deactivate"

      html =
        view
        |> element("#toggle-btn-#{target.id}")
        |> render_click()

      assert html =~ "Reactivate"
    end
  end
end
